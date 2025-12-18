//
//  ClipboardManager.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if os(macOS)
import AppKit
#endif

/// 剪贴板管理器 - 优化剪贴板访问以减少系统提示
/// 注意：iOS 14+ 的系统剪贴板访问提示是系统级别的安全特性，无法完全禁用
/// 但通过统一管理和节流机制，可以减少提示频率
class ClipboardManager {
    static let shared = ClipboardManager()
    
    private var lastCheckedContent: String = ""
    private var lastCheckTime: Date = Date.distantPast
    private let minCheckInterval: TimeInterval = 2.0 // 最小检查间隔2秒，减少访问频率
    
    private init() {}
    
    /// 获取剪贴板内容（带缓存和节流）
    func getClipboardString() -> String? {
        let now = Date()
        
        // 节流：如果距离上次检查时间太短，返回缓存的内容
        // 这样可以减少系统提示的频率
        if now.timeIntervalSince(lastCheckTime) < minCheckInterval {
            return lastCheckedContent.isEmpty ? nil : lastCheckedContent
        }
        
        // 实际访问剪贴板（会触发系统提示，但通过节流可以减少频率）
        #if canImport(UIKit)
        if let string = UIPasteboard.general.string, !string.isEmpty {
            updateCache(string)
            return string
        }
        #elseif os(macOS)
        if let string = NSPasteboard.general.string(forType: .string), !string.isEmpty {
            updateCache(string)
            return string
        }
        #endif
        
        // 如果没有内容，也更新缓存时间，避免频繁检查
        lastCheckTime = now
        return nil
    }
    
    
    /// 更新缓存
    private func updateCache(_ content: String) {
        lastCheckedContent = content
        lastCheckTime = Date()
    }
    
    /// 检查剪贴板是否包含抖音链接
    func hasDouyinURL() -> Bool {
        guard let content = getClipboardString() else { return false }
        return DouyinService.extractURL(from: content) != nil
    }
    
    /// 获取剪贴板中的抖音链接
    func getDouyinURL() -> String? {
        guard let content = getClipboardString() else { return nil }
        return DouyinService.extractURL(from: content)
    }
    
    /// 清除缓存（当用户手动粘贴时调用）
    func clearCache() {
        lastCheckedContent = ""
        lastCheckTime = Date.distantPast
    }
}

