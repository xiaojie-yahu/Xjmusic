//
//  Models.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import Foundation

/// 歌曲模型
struct Song: Identifiable, Codable {
    let id: String
    let title: String
    let author: String
    let audioURL: String
    let douyinURL: String
    let createdAt: Date
    
    init(title: String, author: String, audioURL: String, douyinURL: String) {
        self.id = UUID().uuidString
        self.title = title
        self.author = author
        self.audioURL = audioURL
        self.douyinURL = douyinURL
        self.createdAt = Date()
    }
}

/// 歌单模型
struct Playlist: Identifiable, Codable {
    let id: String
    var name: String
    var songs: [Song]
    let createdAt: Date
    
    init(name: String) {
        self.id = UUID().uuidString
        self.name = name
        self.songs = []
        self.createdAt = Date()
    }
}

