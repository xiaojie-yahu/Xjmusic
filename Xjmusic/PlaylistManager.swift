//
//  PlaylistManager.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import Foundation
import Combine

class PlaylistManager: ObservableObject {
    @Published var playlists: [Playlist] = []
    @Published var isSyncing = false
    @Published var syncError: String?
    
    // 默认API地址
    private let apiURL = "https://by.xiaojieyahu.top/playlists_api.php"
    
    /// 本地缓存文件名
    private let localCacheFileName = "playlists_cache.json"
    
    /// 本地缓存文件路径（Documents 目录）
    private var localCacheURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(localCacheFileName)
    }
    
    init() {
        // 启动时优先加载本地缓存
        loadFromLocalCache()
        // 然后再从服务器拉取最新数据并更新本地缓存
        syncFromServer()
    }
    
    /// 获取或创建歌单
    func getOrCreatePlaylist(name: String) -> Playlist {
        if let index = playlists.firstIndex(where: { $0.name == name }) {
            return playlists[index]
        } else {
            let newPlaylist = Playlist(name: name)
            playlists.append(newPlaylist)
            syncToServer()
            return newPlaylist
        }
    }
    
    /// 添加歌曲到歌单
    func addSong(_ song: Song, toPlaylistName name: String) {
        // 先添加到指定歌单
        if let index = playlists.firstIndex(where: { $0.name == name }) {
            // 检查是否已存在（避免重复）
            if !playlists[index].songs.contains(where: { $0.audioURL == song.audioURL }) {
                var updatedPlaylist = playlists[index]
                updatedPlaylist.songs.append(song)
                playlists[index] = updatedPlaylist
            }
        } else {
            // 创建新歌单
            var newPlaylist = Playlist(name: name)
            newPlaylist.songs.append(song)
            playlists.append(newPlaylist)
        }
        
        // 同时添加到"全部"歌单
        addSongToAllPlaylist(song)
        
        // 直接同步到服务器
        syncToServer()
    }
    
    /// 添加歌曲到"全部"歌单
    private func addSongToAllPlaylist(_ song: Song) {
        let allPlaylistName = "全部"
        if let index = playlists.firstIndex(where: { $0.name == allPlaylistName }) {
            // 检查是否已存在（避免重复）
            if !playlists[index].songs.contains(where: { $0.audioURL == song.audioURL }) {
                var updatedPlaylist = playlists[index]
                updatedPlaylist.songs.append(song)
                playlists[index] = updatedPlaylist
            }
        } else {
            // 创建"全部"歌单
            var allPlaylist = Playlist(name: allPlaylistName)
            allPlaylist.songs.append(song)
            playlists.insert(allPlaylist, at: 0) // 插入到最前面
        }
    }
    
    /// 获取"全部"歌单
    func getAllPlaylist() -> Playlist? {
        return playlists.first { $0.name == "全部" }
    }
    
    /// 删除歌单
    func deletePlaylist(_ playlist: Playlist) {
        // 本地先删除
        playlists.removeAll { $0.id == playlist.id }
        
        // 通知服务器删除该歌单及其中的所有歌曲
        let items = [
            URLQueryItem(name: "name", value: playlist.name)
        ]
        sendDeleteRequest(action: "deletePlaylist", queryItems: items)
    }
    
    /// 从歌单中删除歌曲
    func deleteSong(_ song: Song, fromPlaylist playlist: Playlist) {
        if let playlistIndex = playlists.firstIndex(where: { $0.id == playlist.id }) {
            var updatedPlaylist = playlists[playlistIndex]
            updatedPlaylist.songs.removeAll { $0.id == song.id }
            playlists[playlistIndex] = updatedPlaylist
            
            // 如果删除的不是"全部"歌单，也要从"全部"歌单中删除
            if playlist.name != "全部" {
                if let allPlaylistIndex = playlists.firstIndex(where: { $0.name == "全部" }) {
                    var allPlaylist = playlists[allPlaylistIndex]
                    allPlaylist.songs.removeAll { $0.id == song.id }
                    playlists[allPlaylistIndex] = allPlaylist
                }
            }
            
            // 通知服务器从对应歌单及"全部"歌单中删除这首歌
            let items = [
                URLQueryItem(name: "playlistName", value: playlist.name),
                URLQueryItem(name: "audioURL", value: song.audioURL)
            ]
            sendDeleteRequest(action: "deleteSong", queryItems: items)
        }
    }
    
    /// 确保"全部"歌单存在并在最前面
    private func ensureAllPlaylistExists() {
        let allPlaylistName = "全部"
        if playlists.firstIndex(where: { $0.name == allPlaylistName }) == nil {
            let allPlaylist = Playlist(name: allPlaylistName)
            playlists.insert(allPlaylist, at: 0)
        } else {
            // 如果存在但不在最前面，移动到最前面
            if let index = playlists.firstIndex(where: { $0.name == allPlaylistName }), index != 0 {
                let allPlaylist = playlists.remove(at: index)
                playlists.insert(allPlaylist, at: 0)
            }
        }
    }
    
    /// 更新"全部"歌单（从所有其他歌单收集歌曲）
    func updateAllPlaylist() {
        let allPlaylistName = "全部"
        var allSongs: [Song] = []
        
        // 收集所有歌单的歌曲（排除"全部"歌单本身）
        for playlist in playlists where playlist.name != allPlaylistName {
            for song in playlist.songs {
                if !allSongs.contains(where: { $0.audioURL == song.audioURL }) {
                    allSongs.append(song)
                }
            }
        }
        
        // 更新"全部"歌单
        if let index = playlists.firstIndex(where: { $0.name == allPlaylistName }) {
            var allPlaylist = playlists[index]
            allPlaylist.songs = allSongs
            playlists[index] = allPlaylist
            syncToServer()
        }
    }
    
    /// 合并歌单（追加，避免重复）
    private func mergePlaylists(_ importedPlaylists: [Playlist]) {
        for importedPlaylist in importedPlaylists {
            if let existingIndex = playlists.firstIndex(where: { $0.name == importedPlaylist.name }) {
                // 如果歌单已存在，合并歌曲
                var existingPlaylist = playlists[existingIndex]
                for song in importedPlaylist.songs {
                    if !existingPlaylist.songs.contains(where: { $0.audioURL == song.audioURL }) {
                        existingPlaylist.songs.append(song)
                    }
                }
                playlists[existingIndex] = existingPlaylist
            } else {
                // 如果歌单不存在，直接添加
                playlists.append(importedPlaylist)
            }
        }
        ensureAllPlaylistExists()
    }
    
    // MARK: - 服务器同步功能
    // 同时增加本地 JSON 缓存读写
    
    /// 调用后端删除接口（删除歌单或单曲）
    private func sendDeleteRequest(action: String, queryItems: [URLQueryItem]) {
        guard var components = URLComponents(string: apiURL) else { return }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "action", value: action))
        items.append(contentsOf: queryItems)
        components.queryItems = items
        
        guard let url = components.url else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.timeoutInterval = 10
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    self?.syncError = "删除失败: \(error.localizedDescription)"
                    return
                }
                
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let success = json["success"] as? Bool,
                      success == true else {
                    self?.syncError = "服务器删除失败"
                    return
                }
                
                // 删除成功
                self?.syncError = nil
                self?.saveToLocalCache()
            }
        }.resume()
    }
    
    /// 从本地缓存读取歌单
    private func loadFromLocalCache() {
        guard let url = localCacheURL,
              FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([Playlist].self, from: data)
            playlists = decoded
            ensureAllPlaylistExists()
        } catch {
            print("读取本地歌单缓存失败: \(error)")
        }
    }
    
    /// 将当前歌单写入本地缓存
    private func saveToLocalCache() {
        guard let url = localCacheURL else { return }
        
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(playlists)
            try data.write(to: url, options: .atomic)
        } catch {
            print("写入本地歌单缓存失败: \(error)")
        }
    }
    
    /// 从服务器同步数据
    func syncFromServer() {
        guard let url = URL(string: apiURL) else {
            syncError = "无效的API地址"
            return
        }
        
        isSyncing = true
        syncError = nil
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.isSyncing = false
                
                if let error = error {
                    self?.syncError = "同步失败: \(error.localizedDescription)"
                    return
                }
                
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let success = json["success"] as? Bool,
                      success == true,
                      let playlistsData = json["data"] as? [[String: Any]] else {
                    self?.syncError = "服务器返回数据格式错误"
                    return
                }
                
                // 解析歌单数据
                if let jsonData = try? JSONSerialization.data(withJSONObject: playlistsData),
                   let decoded = try? JSONDecoder().decode([Playlist].self, from: jsonData) {
                    // 直接用服务器数据替换本地数据
                    self?.playlists = decoded
                    self?.ensureAllPlaylistExists()
                    // 同步成功后写入本地缓存
                    self?.saveToLocalCache()
                }
            }
        }.resume()
    }
    
    /// 同步数据到服务器
    func syncToServer() {
        guard let url = URL(string: apiURL) else {
            syncError = "无效的API地址"
            return
        }
        
        isSyncing = true
        syncError = nil
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 10
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        
        guard let jsonData = try? encoder.encode(playlists) else {
            isSyncing = false
            syncError = "编码失败"
            return
        }
        
        request.httpBody = jsonData
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.isSyncing = false
                
                if let error = error {
                    self?.syncError = "同步失败: \(error.localizedDescription)"
                    return
                }
                
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let success = json["success"] as? Bool,
                      success == true else {
                    self?.syncError = "服务器返回错误"
                    return
                }
                
                // 同步成功
                self?.syncError = nil
                // 将最新歌单写入本地缓存
                self?.saveToLocalCache()
            }
        }.resume()
    }
}

