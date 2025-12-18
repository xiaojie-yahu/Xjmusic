//
//  LiveActivityManager.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import Foundation

#if os(iOS)
import ActivityKit
import WidgetKit
import UIKit
#endif

#if os(iOS)
// MARK: - Live Activity 属性
@available(iOS 16.1, *)
struct MusicPlayerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var songTitle: String
        var songAuthor: String
        var isPlaying: Bool
        var currentTime: TimeInterval
        var duration: TimeInterval
    }
    
    var songTitle: String
    var songAuthor: String
}

// MARK: - Live Activity 管理器
@available(iOS 16.1, *)
class LiveActivityManager {
    static let shared = LiveActivityManager()
    
    private var currentActivity: Activity<MusicPlayerAttributes>?
    private var isSupported: Bool = true // 标记是否支持 Live Activity
    
    private init() {
        // 检查是否支持 Live Activity
        checkSupport()
    }
    
    /// 检查 Live Activity 支持
    private func checkSupport() {
        // 检查是否有 Widget Extension
        // 如果没有，静默禁用 Live Activity
        isSupported = ActivityAuthorizationInfo().areActivitiesEnabled
    }
    
    /// 启动 Live Activity（灵动岛）
    func startActivity(songTitle: String, songAuthor: String, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {
        // 如果不支持，直接返回
        guard isSupported else { return }
        
        Task {
            // 再次检查是否支持 Live Activity
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                isSupported = false
                return
            }
            
            let attributes = MusicPlayerAttributes(
                songTitle: songTitle,
                songAuthor: songAuthor
            )
            
            let contentState = MusicPlayerAttributes.ContentState(
                songTitle: songTitle,
                songAuthor: songAuthor,
                isPlaying: isPlaying,
                currentTime: currentTime,
                duration: duration
            )
            
            do {
                // 如果已有活动，先结束
                if let existingActivity = currentActivity {
                    await existingActivity.end(using: nil, dismissalPolicy: .immediate)
                }
                
                // 创建新的 Live Activity
                let activity = try Activity<MusicPlayerAttributes>.request(
                    attributes: attributes,
                    contentState: contentState,
                    pushType: nil
                )
                
                currentActivity = activity
                print("Live Activity 已启动")
            } catch {
                // 捕获错误并禁用 Live Activity，避免重复尝试
                isSupported = false
                // 静默处理错误，不打印（避免控制台噪音）
                // print("启动 Live Activity 失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 更新 Live Activity
    func updateActivity(isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {
        guard isSupported, let activity = currentActivity else { return }
        
        let contentState = MusicPlayerAttributes.ContentState(
            songTitle: activity.attributes.songTitle,
            songAuthor: activity.attributes.songAuthor,
            isPlaying: isPlaying,
            currentTime: currentTime,
            duration: duration
        )
        
        Task {
            do {
                await activity.update(using: contentState)
            } catch {
                // 更新失败，可能 Activity 已失效
                isSupported = false
                currentActivity = nil
            }
        }
    }
    
    /// 更新歌曲信息
    func updateSong(songTitle: String, songAuthor: String, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {
        guard isSupported else { return }
        
        let attributes = MusicPlayerAttributes(
            songTitle: songTitle,
            songAuthor: songAuthor
        )
        
        let contentState = MusicPlayerAttributes.ContentState(
            songTitle: songTitle,
            songAuthor: songAuthor,
            isPlaying: isPlaying,
            currentTime: currentTime,
            duration: duration
        )
        
        if let activity = currentActivity {
            Task {
                do {
                    await activity.update(using: contentState)
                } catch {
                    // 更新失败，尝试重新创建
                    currentActivity = nil
                    startActivity(songTitle: songTitle, songAuthor: songAuthor, isPlaying: isPlaying, currentTime: currentTime, duration: duration)
                }
            }
        } else {
            startActivity(songTitle: songTitle, songAuthor: songAuthor, isPlaying: isPlaying, currentTime: currentTime, duration: duration)
        }
    }
    
    /// 结束 Live Activity
    func endActivity() {
        guard isSupported, let activity = currentActivity else { return }
        
        Task {
            do {
                await activity.end(using: nil, dismissalPolicy: .immediate)
                currentActivity = nil
            } catch {
                // 结束失败，清空引用
                currentActivity = nil
            }
        }
    }
}
#else
// macOS 不支持 Live Activity，提供空实现
class LiveActivityManager {
    static let shared = LiveActivityManager()
    private init() {}
    func startActivity(songTitle: String, songAuthor: String, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {}
    func updateActivity(isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {}
    func updateSong(songTitle: String, songAuthor: String, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {}
    func endActivity() {}
}
#endif

