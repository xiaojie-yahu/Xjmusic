//
//  AudioPlayerManager.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import Foundation
import AVFoundation
import Combine
#if canImport(UIKit)
import UIKit
import MediaPlayer
#endif

/// 播放模式
enum PlayMode {
    case sequential  // 顺序播放（播放完停止）
    case repeatAll   // 列表循环（循环播放整个列表）
    case repeatOne   // 单曲循环
    case shuffle     // 随机播放
    
    var icon: String {
        switch self {
        case .sequential: return "arrow.right.circle"
        case .repeatAll: return "repeat"
        case .repeatOne: return "repeat.1"
        case .shuffle: return "shuffle"
        }
    }
    
    var next: PlayMode {
        switch self {
        case .sequential: return .repeatAll
        case .repeatAll: return .repeatOne
        case .repeatOne: return .shuffle
        case .shuffle: return .sequential
        }
    }
}

class AudioPlayerManager: NSObject, ObservableObject {
    @Published var isPlaying = false
    @Published var currentSong: Song?
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var playMode: PlayMode = .repeatAll  // 默认列表循环
    @Published var enableSkipLast3Seconds: Bool = false // 是否启用“跳过最后3秒”，默认关闭，避免影响流畅度
    
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var playlist: [Song] = []
    private var currentIndex: Int = -1
    private var shuffleHistory: [Int] = [] // 随机播放历史记录
    private var hasSkippedLast3Seconds = false // 防止重复跳过
    private var lastNowPlayingUpdateTimestamp: TimeInterval = 0
    private let nowPlayingUpdateInterval: TimeInterval = 0.5 // 降低更新频率，减少系统压力
    
    #if os(iOS)
    private var liveActivityManager: LiveActivityManager {
        LiveActivityManager.shared
    }
    #endif
    
    override init() {
        super.init()
        setupAudioSession()
        setupRemoteCommandCenter()
    }
    
    deinit {
        stop()
        removeRemoteCommandCenter()
    }
    
    /// 设置音频会话（支持后台播放）
    private func setupAudioSession() {
        #if os(iOS)
        do {
            let audioSession = AVAudioSession.sharedInstance()
            
            // 先取消激活（如果已激活），使用更温和的方式
            if audioSession.isOtherAudioPlaying {
                try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                // 等待一小段时间让其他音频会话释放
                Thread.sleep(forTimeInterval: 0.1)
            } else {
                try? audioSession.setActive(false)
            }
            
            // 设置类别和模式（先不设置蓝牙选项，避免错误）
            try audioSession.setCategory(.playback, mode: .default, options: [.allowAirPlay])
            
            // 激活音频会话
            try audioSession.setActive(true)
        } catch {
            print("音频会话设置失败: \(error)")
            // 尝试使用最简化的配置
            do {
                let audioSession = AVAudioSession.sharedInstance()
                try? audioSession.setActive(false)
                // 只设置基本类别，不设置选项
                try audioSession.setCategory(.playback)
                try audioSession.setActive(true)
            } catch {
                print("音频会话设置失败（简化配置）: \(error)")
                // 如果还是失败，至少尝试设置类别
                do {
                    try AVAudioSession.sharedInstance().setCategory(.playback)
                } catch {
                    print("音频会话设置完全失败: \(error)")
                }
            }
        }
        #endif
    }
    
    /// 设置远程控制中心（锁屏和控制中心）
    private func setupRemoteCommandCenter() {
        #if os(iOS)
        let commandCenter = MPRemoteCommandCenter.shared()
        
        // 播放命令
        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            self?.resume()
            return .success
        }
        
        // 暂停命令
        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        
        // 下一首
        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            self?.playNext()
            return .success
        }
        
        // 上一首
        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            self?.playPrevious()
            return .success
        }
        
        // 进度控制
        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let event = event as? MPChangePlaybackPositionCommandEvent {
                self?.seek(to: event.positionTime)
                return .success
            }
            return .commandFailed
        }
        #endif
    }
    
    /// 移除远程控制中心
    private func removeRemoteCommandCenter() {
        #if os(iOS)
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.playCommand.removeTarget(nil)
        commandCenter.pauseCommand.removeTarget(nil)
        commandCenter.nextTrackCommand.removeTarget(nil)
        commandCenter.previousTrackCommand.removeTarget(nil)
        commandCenter.changePlaybackPositionCommand.removeTarget(nil)
        #endif
    }
    
    /// 更新锁屏和控制中心信息
    private func updateNowPlayingInfo() {
        #if os(iOS)
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            // 结束 Live Activity
            if #available(iOS 16.1, *) {
                liveActivityManager.endActivity()
            }
            return
        }
        
        var nowPlayingInfo: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.author,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        
        // 添加专辑封面（如果有）
        // 这里可以后续添加封面图片
        
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
        
        // 更新 Live Activity（灵动岛）
        if #available(iOS 16.1, *) {
            liveActivityManager.updateSong(
                songTitle: song.title,
                songAuthor: song.author,
                isPlaying: isPlaying,
                currentTime: currentTime,
                duration: duration
            )
        }
        #endif
    }
    
    /// 设置播放列表
    func setPlaylist(_ songs: [Song], startIndex: Int = 0) {
        playlist = songs
        currentIndex = startIndex >= 0 && startIndex < songs.count ? startIndex : -1
        shuffleHistory = []
    }
    
    /// 播放歌曲
    func play(_ song: Song, fromPlaylist songs: [Song]? = nil) {
        // 如果提供了播放列表，设置它
        if let songs = songs, !songs.isEmpty {
            if let index = songs.firstIndex(where: { $0.id == song.id }) {
                setPlaylist(songs, startIndex: index)
            } else {
                // 如果歌曲不在列表中，添加到列表末尾
                var newPlaylist = songs
                newPlaylist.append(song)
                setPlaylist(newPlaylist, startIndex: newPlaylist.count - 1)
            }
        } else if playlist.isEmpty {
            // 如果没有播放列表且当前列表为空，创建一个只包含当前歌曲的列表
            setPlaylist([song], startIndex: 0)
        } else if let index = playlist.firstIndex(where: { $0.id == song.id }) {
            // 如果歌曲在当前播放列表中，更新索引
            currentIndex = index
        } else {
            // 如果歌曲不在当前列表中，添加到列表末尾
            playlist.append(song)
            currentIndex = playlist.count - 1
        }
        
        // 如果是同一首歌，切换播放/暂停
        if currentSong?.id == song.id {
            if isPlaying {
                pause()
            } else {
                resume()
            }
            return
        }
        
        // 停止当前播放
        stop()
        
        // 设置新歌曲
        currentSong = song
        hasSkippedLast3Seconds = false // 重置跳过标志
        
        // 确保索引有效
        if currentIndex < 0 || currentIndex >= playlist.count {
            if let index = playlist.firstIndex(where: { $0.id == song.id }) {
                currentIndex = index
            } else {
                currentIndex = 0
            }
        }
        
        print("播放歌曲: \(song.title), 播放列表大小: \(playlist.count), 当前索引: \(currentIndex)")
        
        guard let url = URL(string: song.audioURL) else {
            print("无效的音频URL: \(song.audioURL)")
            return
        }
        
        // 创建播放器
        let asset = AVURLAsset(url: url)
        // 提前加载元数据 & 时长，有助于更早拿到 duration，减少后面频繁计算
        asset.loadValuesAsynchronously(forKeys: ["duration"]) { }
        
        let playerItem = AVPlayerItem(asset: asset)
        // 提前多缓冲一些，尽量减少网络波动导致的卡顿（单位：秒）
        // 数值越大，开始播放前会多等一点，但播放过程中更不容易一卡一卡
        playerItem.preferredForwardBufferDuration = 20
        // 允许在暂停时继续利用网络缓冲，减少继续播放时的卡顿
        playerItem.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        
        let player = AVPlayer(playerItem: playerItem)
        // 让系统自动等待缓冲以减少中途停顿
        player.automaticallyWaitsToMinimizeStalling = true
        self.player = player
        
        // 监听播放状态
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: playerItem
        )
        
        // 监听时间更新
        // 这里不需要特别高的频率，0.25s 一次够用，可以减少主线程压力
        let interval = CMTime(seconds: 0.25, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            let currentTimeSeconds = time.seconds
            
            // 确保当前时间是有效的
            guard currentTimeSeconds.isFinite && currentTimeSeconds >= 0 else { return }
            
            self.currentTime = currentTimeSeconds
            
            // 获取时长
            if let itemDuration = self.player?.currentItem?.duration,
               itemDuration.isValid && !itemDuration.isIndefinite {
                let durationSeconds = itemDuration.seconds
                if durationSeconds.isFinite && durationSeconds > 0 {
                    self.duration = durationSeconds
                    
                    // 降低锁屏/控制中心信息更新频率，避免频繁刷新导致系统负担过高
                    let now = Date().timeIntervalSince1970
                    if now - self.lastNowPlayingUpdateTimestamp >= self.nowPlayingUpdateInterval {
                        self.lastNowPlayingUpdateTimestamp = now
                        self.updateNowPlayingInfo()
                    }
                    
                    // 可选：是否跳过最后3秒
                    if self.enableSkipLast3Seconds {
                        let remainingTime = durationSeconds - currentTimeSeconds
                        if remainingTime <= 3.0 && remainingTime > 0 && !self.hasSkippedLast3Seconds {
                            print("🎵 检测到剩余时间 \(String(format: "%.2f", remainingTime)) 秒，立即跳过最后3秒（不播放）")
                            // 立即停止播放并跳到下一首，不播放最后3秒
                            self.hasSkippedLast3Seconds = true
                            // 立即停止，不等待
                            self.player?.pause()
                            self.isPlaying = false
                            self.skipLast3Seconds()
                        }
                    }
                }
            } else if self.duration > 0, self.enableSkipLast3Seconds {
                // 如果 duration 已经设置过，使用存储的值（只在启用跳过逻辑时检查）
                let remainingTime = self.duration - currentTimeSeconds
                if remainingTime <= 3.0 && remainingTime > 0 && !self.hasSkippedLast3Seconds {
                    print("🎵 检测到剩余时间 \(String(format: "%.2f", remainingTime)) 秒，立即跳过最后3秒（不播放）")
                    self.hasSkippedLast3Seconds = true
                    // 立即停止，不等待
                    self.player?.pause()
                    self.isPlaying = false
                    self.skipLast3Seconds()
                }
            }
        }
        
        // 开始播放
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }
    
    /// 暂停播放
    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }
    
    /// 继续播放
    func resume() {
        player?.play()
        isPlaying = true
        updateNowPlayingInfo()
    }
    
    /// 停止播放
    func stop() {
        player?.pause()
        
        // 先移除观察者，再清空 player
        if let observer = timeObserver, let currentPlayer = player {
            currentPlayer.removeTimeObserver(observer)
            timeObserver = nil
        }
        
        NotificationCenter.default.removeObserver(self)
        
        player = nil
        currentSong = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        currentIndex = -1
        hasSkippedLast3Seconds = false
        
        updateNowPlayingInfo()
    }
    
    /// 跳过最后3秒（立即停止，不播放最后3秒内容）
    private func skipLast3Seconds() {
        print("⏭️ 执行跳过最后3秒，当前播放模式: \(playMode)")
        
        // 立即停止当前播放，不播放最后3秒
        player?.pause()
        player?.seek(to: .zero) // 重置播放位置，确保完全停止
        isPlaying = false
        
        // 根据播放模式处理
        switch playMode {
        case .repeatOne:
            // 单曲循环：重新播放当前歌曲
            if let song = currentSong {
                print("🔄 单曲循环模式，重新播放: \(song.title)")
                // 延迟一小段时间确保播放器完全停止
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.play(song, fromPlaylist: self.playlist.isEmpty ? nil : self.playlist)
                }
            }
        case .sequential, .repeatAll, .shuffle:
            // 顺序播放、列表循环或随机播放：播放下一首
            if !playlist.isEmpty {
                print("⏭️ 播放下一首，当前列表大小: \(playlist.count)")
                // 延迟一小段时间确保播放器完全停止
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.playNext()
                }
            } else {
                print("⏹️ 播放列表为空，停止播放")
                stop()
            }
        }
    }
    
    /// 播放完成（后台播放时也会触发）
    @objc private func playerDidFinishPlaying() {
        // 确保在主线程执行
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            switch self.playMode {
            case .repeatOne:
                // 单曲循环：重新播放当前歌曲
                if let song = self.currentSong {
                    self.play(song, fromPlaylist: self.playlist.isEmpty ? nil : self.playlist)
                }
            case .sequential, .repeatAll, .shuffle:
                // 顺序播放、列表循环或随机播放：播放下一首
                if !self.playlist.isEmpty {
                    self.playNext()
                } else {
                    self.stop()
                }
            }
        }
    }
    
    /// 播放下一首
    func playNext() {
        // 如果播放列表为空，尝试从"全部"歌单获取
        if playlist.isEmpty {
            print("播放列表为空，尝试获取全部歌单...")
            // 这里无法直接访问 PlaylistManager，所以返回
            print("播放列表为空，无法播放下一首")
            return
        }
        
        guard !playlist.isEmpty else {
            print("播放列表为空，无法播放下一首")
            return
        }
        
        let nextIndex: Int
        switch playMode {
        case .sequential:
            // 顺序播放：下一首，如果到末尾则停止
            nextIndex = currentIndex + 1
            if nextIndex >= playlist.count {
                stop()
                return
            }
        case .repeatAll:
            // 列表循环：下一首，如果到末尾则回到第一首
            nextIndex = (currentIndex + 1) % playlist.count
        case .shuffle:
            // 随机播放：从未播放的歌曲中随机选择
            var availableIndices = Array(0..<playlist.count)
            // 移除已播放的
            availableIndices.removeAll { shuffleHistory.contains($0) }
            // 如果都播放过了，重置历史
            if availableIndices.isEmpty {
                shuffleHistory = []
                availableIndices = Array(0..<playlist.count)
            }
            nextIndex = availableIndices.randomElement() ?? 0
            shuffleHistory.append(nextIndex)
        case .repeatOne:
            // 单曲循环不应该调用这个，但为了安全还是处理
            if let song = currentSong {
                play(song, fromPlaylist: playlist)
            }
            return
        }
        
        currentIndex = nextIndex
        print("播放下一首，索引: \(nextIndex), 歌曲: \(playlist[nextIndex].title)")
        play(playlist[nextIndex], fromPlaylist: playlist)
    }
    
    /// 播放上一首
    func playPrevious() {
        guard !playlist.isEmpty else {
            print("播放列表为空，无法播放上一首")
            return
        }
        
        let prevIndex: Int
        switch playMode {
        case .sequential:
            // 顺序播放：上一首，如果到开头则停止
            if currentIndex > 0 {
                prevIndex = currentIndex - 1
            } else {
                stop()
                return
            }
        case .repeatAll:
            // 列表循环：上一首，如果到开头则回到最后一首
            prevIndex = currentIndex > 0 ? currentIndex - 1 : playlist.count - 1
        case .shuffle:
            // 随机播放：从历史记录中取上一首
            if shuffleHistory.count > 1 {
                shuffleHistory.removeLast() // 移除当前
                if let last = shuffleHistory.last {
                    prevIndex = last
                } else {
                    prevIndex = currentIndex > 0 ? currentIndex - 1 : playlist.count - 1
                }
            } else {
                prevIndex = currentIndex > 0 ? currentIndex - 1 : playlist.count - 1
            }
        case .repeatOne:
            // 单曲循环：重新播放当前歌曲
            if let song = currentSong {
                play(song, fromPlaylist: playlist)
            }
            return
        }
        
        currentIndex = prevIndex
        print("播放上一首，索引: \(prevIndex), 歌曲: \(playlist[prevIndex].title)")
        play(playlist[prevIndex], fromPlaylist: playlist)
    }
    
    /// 切换播放模式
    func togglePlayMode() {
        playMode = playMode.next
    }
    
    /// 跳转到指定时间
    func seek(to time: TimeInterval) {
        let cmTime = CMTime(seconds: time, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        player?.seek(to: cmTime)
        updateNowPlayingInfo()
    }
}
