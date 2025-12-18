//
//  DouyinService.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import Foundation

/// 提取结果
struct ExtractResult {
    let audioURL: String
    let author: String
    let title: String
}

class DouyinService {
    
    // 最大重试次数
    private static let maxRetries = 3
    
    // 请求节流：记录上次请求时间
    private static var lastRequestTime: Date?
    private static let minRequestInterval: TimeInterval = 2.0 // 最小请求间隔（秒）
    
    /// 从文本中提取抖音URL
    static func extractURL(from text: String) -> String? {
        // 匹配抖音短链接格式（支持下划线、连字符等字符）
        let patterns = [
            #"https?://v\.douyin\.com/[A-Za-z0-9_\-]+/?"#,
            #"https?://www\.iesdouyin\.com/share/video/\d+"#,
            #"https?://www\.douyin\.com/video/\d+"#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []),
               let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)),
               let range = Range(match.range, in: text) {
                var url = String(text[range])
                // 确保短链接URL以/结尾
                if url.contains("v.douyin.com") && !url.hasSuffix("/") {
                    url += "/"
                }
                return url
            }
        }
        return nil
    }
    
    /// 请求节流
    private static func throttleRequest() async {
        if let lastTime = lastRequestTime {
            let elapsed = Date().timeIntervalSince(lastTime)
            if elapsed < minRequestInterval {
                let waitTime = minRequestInterval - elapsed
                print("请求节流：等待 \(String(format: "%.1f", waitTime)) 秒...")
                try? await Task.sleep(nanoseconds: UInt64(waitTime * 1_000_000_000))
            }
        }
        lastRequestTime = Date()
    }
    
    /// 从抖音链接中提取音频URL和作者信息
    static func extractAudioInfo(from urlString: String) async throws -> ExtractResult {
        // 请求节流
        await throttleRequest()
        
        // 0. 如果输入是文本，先提取URL
        let cleanURL = extractURL(from: urlString) ?? urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !cleanURL.isEmpty else {
            throw NSError(domain: "DouyinService", code: 4, userInfo: [NSLocalizedDescriptionKey: "未找到有效的抖音链接"])
        }
        
        var lastError: Error?
        
        // 重试机制
        for attempt in 1...maxRetries {
            do {
                // 1. 解析短链接获取真实URL
                let realURL = try await resolveShortURLWithRetry(cleanURL, attempt: attempt)
                print("解析后的真实URL (尝试\(attempt)): \(realURL)")
                
                // 验证URL是否有效（短链接也允许继续）
                if !isValidVideoURL(realURL) && !realURL.contains("v.douyin.com") {
                    print("URL无效（可能被限流），等待后重试...")
                    if attempt < maxRetries {
                        // 增加等待时间，避免被限流
                        let waitTime = UInt64(1_500_000_000 * attempt) // 1.5秒 * 尝试次数
                        try await Task.sleep(nanoseconds: waitTime)
                        continue
                    }
                    throw NSError(domain: "DouyinService", code: 5, userInfo: [NSLocalizedDescriptionKey: "抖音服务繁忙，请稍后再试"])
                }
                
                // 如果是短链接，尝试直接获取页面（可能包含重定向信息）
                if realURL.contains("v.douyin.com") {
                    print("检测到短链接，尝试直接获取页面内容...")
                }
                
                // 2. 获取页面内容
                guard let pageContent = try await fetchPageContent(realURL) else {
                    throw NSError(domain: "DouyinService", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法获取页面内容"])
                }
                
                // 3. 提取媒体URL
                guard let mediaURL = extractMediaURL(from: pageContent) else {
                    throw NSError(domain: "DouyinService", code: 2, userInfo: [NSLocalizedDescriptionKey: "无法从页面中提取媒体URL"])
                }
                
                // 4. 提取作者名称
                let author = extractAuthor(from: pageContent) ?? "未知作者"
                
                // 5. 提取标题
                let title = extractTitle(from: pageContent) ?? "未知标题"
                
                print("成功提取 - 作者: \(author), 标题: \(title)")
                
                return ExtractResult(audioURL: mediaURL, author: author, title: title)
                
            } catch {
                lastError = error
                print("提取失败 (尝试\(attempt)): \(error.localizedDescription)")
                if attempt < maxRetries {
                    // 错误后等待更长时间
                    try await Task.sleep(nanoseconds: UInt64(2_000_000_000 * attempt))
                }
            }
        }
        
        throw lastError ?? NSError(domain: "DouyinService", code: 6, userInfo: [NSLocalizedDescriptionKey: "提取失败，请稍后重试"])
    }
    
    /// 验证URL是否是有效的视频页面URL
    private static func isValidVideoURL(_ url: String) -> Bool {
        // 短链接本身是有效的（需要解析）
        if url.contains("v.douyin.com/") {
            return true
        }
        
        // 首先检查是否包含视频相关路径（优先判断有效性）
        let validPatterns = [
            "share/video/",
            "/video/",
            "note/",
            "modal_id="
        ]
        
        for pattern in validPatterns {
            if url.contains(pattern) {
                return true
            }
        }
        
        // iesdouyin 的链接如果包含video也是有效的
        if url.contains("iesdouyin.com") && url.contains("video") {
            return true
        }
        
        // 排除首页和其他无效URL
        let invalidPatterns = [
            "www.douyin.com/home",
            "www.douyin.com/discover",
            "www.douyin.com/search",
            "douyin.com/home",
            "douyin.com/discover",
            "douyin.com/search"
        ]
        
        for pattern in invalidPatterns {
            if url.contains(pattern) {
                return false
            }
        }
        
        // 检查是否是纯首页 (douyin.com/ 后面没有有效路径)
        if let urlObj = URL(string: url),
           let host = urlObj.host,
           host.hasSuffix("douyin.com") {
            let path = urlObj.path
            if path.isEmpty || path == "/" {
                return false
            }
        }
        
        return false
    }
    
    /// 从抖音链接中提取音频URL（兼容旧接口）
    static func extractAudioURL(from urlString: String) async throws -> String? {
        let result = try await extractAudioInfo(from: urlString)
        return result.audioURL
    }
    
    /// 带重试的短链接解析
    private static func resolveShortURLWithRetry(_ urlString: String, attempt: Int) async throws -> String {
        // 如果已经是长链接，直接返回
        if urlString.contains("iesdouyin.com/share/video/") || urlString.contains("douyin.com/video/") {
            return urlString
        }
        
        // 如果是短链接，需要解析
        guard urlString.contains("v.douyin.com") else {
            return urlString
        }
        
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "DouyinService", code: 3, userInfo: [NSLocalizedDescriptionKey: "无效的URL"])
        }
        
        print("开始解析短链接: \(urlString)")
        
        // 方法1：使用自定义重定向处理（最可靠）
        if let result = try? await resolveWithCustomSession(url, attempt: attempt) {
            print("方法1解析结果: \(result)")
            if result != urlString && isValidVideoURL(result) {
                return result
            }
        }
        
        // 方法2：使用 HEAD 请求获取重定向
        if let result = try? await resolveWithHeadRequest(url, attempt: attempt) {
            print("方法2解析结果: \(result)")
            if result != urlString && isValidVideoURL(result) {
                return result
            }
        }
        
        // 方法3：直接获取页面并从中提取
        if let result = try? await resolveByFetchingPage(url, attempt: attempt) {
            print("方法3解析结果: \(result)")
            if result != urlString && isValidVideoURL(result) {
                return result
            }
        }
        
        // 如果所有方法都失败，返回原链接（让后续步骤尝试直接处理）
        print("所有解析方法失败，返回原链接")
        return urlString
    }
    
    /// 方法1：使用自定义Session解析（跟踪所有重定向）
    private static func resolveWithCustomSession(_ url: URL, attempt: Int) async throws -> String {
        let config = URLSessionConfiguration.default
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = true
        config.httpAdditionalHeaders = [
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8",
            "Accept-Language": "zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7",
            "Accept-Encoding": "gzip, deflate, br",
            "Connection": "keep-alive",
            "Upgrade-Insecure-Requests": "1",
            "Sec-Fetch-Dest": "document",
            "Sec-Fetch-Mode": "navigate",
            "Sec-Fetch-Site": "none",
            "Cache-Control": "max-age=0"
        ]
        
        var finalURL: URL? = nil
        let handler = RedirectTrackingHandler()
        handler.onRedirect = { redirectedURL in
            finalURL = redirectedURL
        }
        
        let session = URLSession(configuration: config, delegate: handler, delegateQueue: nil)
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(getUserAgent(for: attempt), forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        request.setValue("gzip, deflate, br", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("1", forHTTPHeaderField: "Upgrade-Insecure-Requests")
        request.setValue("https://www.douyin.com", forHTTPHeaderField: "Referer")
        request.setValue("max-age=0", forHTTPHeaderField: "Cache-Control")
        request.timeoutInterval = 20
        
        do {
            let (data, response) = try await session.data(for: request)
            
            // 如果响应是HTML，尝试从中提取视频ID
            if let httpResponse = response as? HTTPURLResponse,
               let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type"),
               contentType.contains("text/html"),
               let html = String(data: data, encoding: .utf8) {
                // 尝试从HTML中提取视频ID
                if let videoId = extractVideoIdFromHTML(html) {
                    return "https://www.iesdouyin.com/share/video/\(videoId)/"
                }
            }
            
            // 优先使用跟踪到的最终URL
            if let trackedURL = finalURL, isValidVideoURL(trackedURL.absoluteString) {
                return trackedURL.absoluteString
            }
            
            // 其次使用响应中的URL
            if let httpResponse = response as? HTTPURLResponse,
               let responseURL = httpResponse.url,
               responseURL.absoluteString != url.absoluteString,
               isValidVideoURL(responseURL.absoluteString) {
                return responseURL.absoluteString
            }
        } catch {
            print("方法1解析错误: \(error.localizedDescription)")
        }
        
        return url.absoluteString
    }
    
    /// 从HTML中提取视频ID
    private static func extractVideoIdFromHTML(_ html: String) -> String? {
        let patterns = [
            #"\"aweme_id\"\s*:\s*\"(\d+)\""#,
            #"\"itemId\"\s*:\s*\"(\d+)\""#,
            #"video[_/]id[=:](\d+)"#,
            #"/video/(\d+)"#,
            #"iesdouyin\.com/share/video/(\d+)"#,
            #"douyin\.com/video/(\d+)"#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
               let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: html.utf16.count)),
               let range = Range(match.range(at: 1), in: html) {
                let videoId = String(html[range])
                if videoId.count >= 10 && videoId.count <= 20 { // 视频ID通常是10-20位数字
                    return videoId
                }
            }
        }
        return nil
    }
    
    /// 方法2：使用HEAD请求解析
    private static func resolveWithHeadRequest(_ url: URL, attempt: Int) async throws -> String {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue(getUserAgent(for: attempt), forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.douyin.com", forHTTPHeaderField: "Referer")
        request.timeoutInterval = 8
        
        let (_, response) = try await URLSession.shared.data(for: request)
        
        if let httpResponse = response as? HTTPURLResponse {
            if let location = httpResponse.value(forHTTPHeaderField: "Location"), !location.isEmpty {
                return location
            }
            if let finalURL = httpResponse.url?.absoluteString {
                return finalURL
            }
        }
        
        return url.absoluteString
    }
    
    /// 方法3：通过获取页面内容解析
    private static func resolveByFetchingPage(_ url: URL, attempt: Int) async throws -> String {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(getUserAgent(for: attempt), forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        request.setValue("gzip, deflate, br", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("https://www.douyin.com", forHTTPHeaderField: "Referer")
        request.setValue("1", forHTTPHeaderField: "Upgrade-Insecure-Requests")
        request.timeoutInterval = 15
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        // 优先返回最终URL
        if let httpResponse = response as? HTTPURLResponse,
           let finalURL = httpResponse.url?.absoluteString,
           isValidVideoURL(finalURL) {
            return finalURL
        }
        
        // 从页面内容中提取视频ID
        if let html = String(data: data, encoding: .utf8) {
            if let videoId = extractVideoIdFromHTML(html) {
                return "https://www.iesdouyin.com/share/video/\(videoId)/"
            }
        }
        
        return url.absoluteString
    }
    
    /// 获取不同的 User-Agent
    private static func getUserAgent(for attempt: Int) -> String {
        let userAgents = [
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1",
            "Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Mobile Safari/537.36",
            "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/20G75 [FBAN/FBIOS;FBDV/iPhone14,2;FBMD/iPhone;FBSN/iOS;FBSV/16.6;FBSS/3;FBID/phone;FBLC/zh_CN;FBOP/5]"
        ]
        return userAgents[(attempt - 1) % userAgents.count]
    }
    
    /// 获取页面内容
    private static func fetchPageContent(_ urlString: String) async throws -> String? {
        guard let url = URL(string: urlString) else { return nil }
        
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        request.setValue("gzip, deflate, br", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("https://www.douyin.com", forHTTPHeaderField: "Referer")
        request.setValue("1", forHTTPHeaderField: "Upgrade-Insecure-Requests")
        request.setValue("max-age=0", forHTTPHeaderField: "Cache-Control")
        request.timeoutInterval = 20
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return String(data: data, encoding: .utf8)
    }
    
    /// 直接从HTML中匹配媒体URL
    private static func extractMediaURL(from html: String) -> String? {
        let patterns = [
            #"\"video\"\s*:\s*\{[^}]*\"play_addr\"\s*:\s*\{[^}]*\"url_list\"\s*:\s*\[\s*\"([^\"]+)\""#,
            #"\"music\"\s*:\s*\{[^}]*\"play_url\"\s*:\s*\{[^}]*\"url_list\"\s*:\s*\[\s*\"([^\"]+)\""#,
            #"\"music\"\s*:\s*\{[^}]*\"play_url\"\s*:\s*\"([^\"]+)\""#,
            #"\"play_addr\"\s*:\s*\{\s*\"url_list\"\s*:\s*\[\s*\"([^\"]+)\""#,
            #"\"play_url\"\s*:\s*\{[^}]*\"url_list\"\s*:\s*\[\s*\"([^\"]+)\""#,
            #"\"play_url\"\s*:\s*\"([^\"]+)\""#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
               let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: html.utf16.count)),
               let range = Range(match.range(at: 1), in: html) {
                var url = String(html[range])
                url = url.replacingOccurrences(of: "\\/", with: "/")
                url = url.replacingOccurrences(of: "\\u002F", with: "/")
                url = url.replacingOccurrences(of: "\\\"", with: "")
                url = url.trimmingCharacters(in: .whitespacesAndNewlines)
                
                if url.hasPrefix("http") {
                    return url
                }
            }
        }
        
        return nil
    }
    
    /// 提取作者名称
    private static func extractAuthor(from html: String) -> String? {
        let patterns = [
            #"\"nickname\"\s*:\s*\"([^\"]+)\""#,
            #"\"author\"\s*:\s*\{[^}]*\"nickname\"\s*:\s*\"([^\"]+)\""#,
            #"\"user\"\s*:\s*\{[^}]*\"nickname\"\s*:\s*\"([^\"]+)\""#,
            #"\"authorName\"\s*:\s*\"([^\"]+)\""#,
            #"<title>([^<]*的作品)[^<]*</title>"#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
               let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: html.utf16.count)),
               let range = Range(match.range(at: 1), in: html) {
                var author = String(html[range])
                author = decodeUnicodeEscapes(author)
                author = author.replacingOccurrences(of: "\\\"", with: "")
                author = author.trimmingCharacters(in: .whitespacesAndNewlines)
                
                if author.hasSuffix("的作品") {
                    author = String(author.dropLast(3))
                }
                
                if !author.isEmpty {
                    return author
                }
            }
        }
        
        return nil
    }
    
    /// 提取标题
    private static func extractTitle(from html: String) -> String? {
        let patterns = [
            #"\"desc\"\s*:\s*\"([^\"]+)\""#,
            #"\"description\"\s*:\s*\"([^\"]+)\""#,
            #"\"title\"\s*:\s*\"([^\"]+)\""#,
            #"<meta\s+property=\"og:title\"\s+content=\"([^\"]+)\""#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
               let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: html.utf16.count)),
               let range = Range(match.range(at: 1), in: html) {
                var title = String(html[range])
                title = decodeUnicodeEscapes(title)
                title = title.replacingOccurrences(of: "\\\"", with: "")
                title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                
                if !title.isEmpty && title.count < 100 {
                    return title
                }
            }
        }
        
        return nil
    }
    
    /// 解码 Unicode 转义序列
    private static func decodeUnicodeEscapes(_ string: String) -> String {
        var result = string
        
        let pattern = #"\\u([0-9A-Fa-f]{4})"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
            let nsString = result as NSString
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: nsString.length))
            
            for match in matches.reversed() {
                if let codeRange = Range(match.range(at: 1), in: result),
                   let codePoint = UInt32(result[codeRange], radix: 16),
                   let scalar = Unicode.Scalar(codePoint) {
                    let char = String(Character(scalar))
                    if let fullRange = Range(match.range, in: result) {
                        result.replaceSubrange(fullRange, with: char)
                    }
                }
            }
        }
        
        return result
    }
}

/// 重定向处理代理（基础版）
class RedirectHandler: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request)
    }
}

/// 重定向跟踪代理（跟踪所有重定向）
class RedirectTrackingHandler: NSObject, URLSessionTaskDelegate {
    var onRedirect: ((URL) -> Void)?
    var finalURL: URL?
    
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if let newURL = request.url {
            finalURL = newURL
            onRedirect?(newURL)
            print("重定向到: \(newURL.absoluteString)")
        }
        completionHandler(request)
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let url = finalURL {
            onRedirect?(url)
        }
    }
}
