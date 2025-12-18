//
//  ContentView.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if os(macOS)
import AppKit
#endif

// MARK: - 主视图
struct ContentView: View {
    @StateObject private var playlistManager = PlaylistManager()
    @StateObject private var audioPlayer = AudioPlayerManager()
    @State private var douyinURL: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String = ""
    @State private var showingPlayer = false
    @State private var showingAbout = false
    @State private var animateBackground = false
    @State private var autoParseEnabled: Bool = true
    @State private var lastClipboardContent: String = ""
    #if os(macOS)
    @State private var selectedPlaylist: Playlist?
    #endif
    
    var body: some View {
        #if os(macOS)
        macOSLayout
        #else
        iOSLayout
        #endif
    }
    
    // MARK: - iOS 布局（保持现状）
    private var iOSLayout: some View {
        NavigationView {
            ZStack {
                // 动态背景
                AnimatedBackground(animate: $animateBackground)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // 顶部标题区域
                    HeaderView(onAboutTap: { showingAbout = true })
                    
                    ScrollView {
                        VStack(spacing: 20) {
                            // 输入卡片
                            InputCard(
                                douyinURL: $douyinURL,
                                isLoading: $isLoading,
                                errorMessage: $errorMessage,
                                autoParseEnabled: $autoParseEnabled,
                                onExtract: extractAudio,
                                onPaste: { text in
                                    lastClipboardContent = text
                                }
                            )
                            
                            // 歌单列表
                            PlaylistsSection(
                                playlistManager: playlistManager,
                                audioPlayer: audioPlayer
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, audioPlayer.currentSong != nil ? 120 : 20)
                    }
                }
                
                // 底部播放器
                if audioPlayer.currentSong != nil {
                    VStack {
                        Spacer()
                        MiniPlayerView(audioPlayer: audioPlayer, showFullPlayer: $showingPlayer)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                }
            }
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
        }
        #if os(iOS)
        .navigationViewStyle(StackNavigationViewStyle())
        #endif
        .onAppear {
            animateBackground = true
            checkClipboardOnAppear()
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            checkClipboardOnForeground()
        }
        #endif
        .sheet(isPresented: $showingPlayer) {
            FullPlayerView(audioPlayer: audioPlayer)
        }
        .sheet(isPresented: $showingAbout) {
            AboutView()
        }
    }
    
    // MARK: - macOS 布局
    #if os(macOS)
    private var macOSLayout: some View {
        NavigationSplitView {
            List {
                Section {
                    HStack {
                        Image(systemName: "music.note.list")
                            .foregroundStyle(AppTheme.primaryGradient)
                        Text("我的歌单")
                            .font(.headline)
                    }
                }
                
                if playlistManager.playlists.isEmpty {
                    Text("暂无歌单，先在右侧粘贴抖音链接吧")
                        .foregroundColor(AppTheme.textSecondary)
                } else {
                    ForEach(playlistManager.playlists) { playlist in
                        Button {
                            selectedPlaylist = playlist
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "folder.fill")
                                    .foregroundColor(AppTheme.accentColor)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name)
                                        .foregroundColor(AppTheme.textPrimary)
                                    Text("\(playlist.songs.count) 首歌曲")
                                        .font(.caption)
                                        .foregroundColor(AppTheme.textSecondary)
                                }
                                
                                Spacer()
                                
                                if playlist.songs.contains(where: { $0.id == audioPlayer.currentSong?.id }) {
                                    Image(systemName: "waveform")
                                        .foregroundColor(AppTheme.accentColor)
                                }
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        } detail: {
            if let playlist = selectedPlaylist,
               let current = playlistManager.playlists.first(where: { $0.id == playlist.id }) {
                ZStack {
                    AppTheme.backgroundGradient
                        .ignoresSafeArea()
                    
                    ScrollView {
                        VStack(spacing: 20) {
                            // 顶部输入卡片（桌面端居中窄布局）
                            InputCard(
                                douyinURL: $douyinURL,
                                isLoading: $isLoading,
                                errorMessage: $errorMessage,
                                autoParseEnabled: $autoParseEnabled,
                                onExtract: extractAudio,
                                onPaste: { text in
                                    lastClipboardContent = text
                                }
                            )
                            .frame(maxWidth: 720)
                            .padding(.top, 12)
                            
                            // 歌单详情
                            PlaylistDetailView(
                                playlist: current,
                                playlistManager: playlistManager,
                                audioPlayer: audioPlayer
                            )
                            .frame(maxWidth: 900)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.horizontal, 24)
                        .padding(.bottom, audioPlayer.currentSong != nil ? 120 : 24)
                    }
                    
                    // 底部迷你播放器
                    if audioPlayer.currentSong != nil {
                        VStack {
                            Spacer()
                            MiniPlayerView(audioPlayer: audioPlayer, showFullPlayer: $showingPlayer)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        .ignoresSafeArea(.container, edges: .bottom)
                    }
                }
            } else {
                ZStack {
                    AppTheme.backgroundGradient
                        .ignoresSafeArea()
                    
                    VStack(spacing: 12) {
                        // 顶部输入卡片
                        InputCard(
                            douyinURL: $douyinURL,
                            isLoading: $isLoading,
                            errorMessage: $errorMessage,
                            autoParseEnabled: $autoParseEnabled,
                            onExtract: extractAudio,
                            onPaste: { text in
                                lastClipboardContent = text
                            }
                        )
                        .frame(maxWidth: 720)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                        
                        Image(systemName: "music.note.list")
                            .font(.system(size: 40))
                            .foregroundStyle(AppTheme.primaryGradient)
                        
                        Text("选择左侧歌单查看详情")
                            .font(.headline)
                            .foregroundColor(AppTheme.textPrimary)
                        
                        Text("或者先粘贴抖音链接，创建你的第一个歌单")
                            .font(.subheadline)
                            .foregroundColor(AppTheme.textSecondary)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Text("XJ Music")
                    .font(.headline)
            }
            ToolbarItem(placement: .automatic) {
                Button {
                    showingAbout = true
                } label: {
                    Label("关于", systemImage: "info.circle")
                }
            }
        }
        .onAppear {
            animateBackground = true
            checkClipboardOnAppear()
        }
        .sheet(isPresented: $showingPlayer) {
            FullPlayerView(audioPlayer: audioPlayer)
        }
        .sheet(isPresented: $showingAbout) {
            AboutView()
        }
    }
    #endif
    
    private func extractAudio() {
        isLoading = true
        errorMessage = ""
        
        let extractedURL = DouyinService.extractURL(from: douyinURL) ?? douyinURL.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !extractedURL.isEmpty else {
            errorMessage = "未找到有效的抖音链接"
            isLoading = false
            return
        }
        
        Task {
            do {
                let result = try await DouyinService.extractAudioInfo(from: extractedURL)
                
                await MainActor.run {
                    let song = Song(
                        title: result.title,
                        author: result.author,
                        audioURL: result.audioURL,
                        douyinURL: extractedURL
                    )
                    
                    playlistManager.addSong(song, toPlaylistName: result.author)
                    douyinURL = ""
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "提取失败: \(error.localizedDescription)"
                    isLoading = false
                }
            }
        }
    }
    
    // MARK: - 剪贴板自动解析
    private func checkClipboardOnAppear() {
        guard autoParseEnabled else { return }
        
        // 使用 ClipboardManager 来减少系统提示
        if let clipboardText = ClipboardManager.shared.getClipboardString(),
           !clipboardText.isEmpty,
           clipboardText != lastClipboardContent {
            lastClipboardContent = clipboardText
            if DouyinService.extractURL(from: clipboardText) != nil {
                // 延迟一点执行，确保UI已加载
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5秒
                    await MainActor.run {
                        autoExtractFromClipboard(clipboardText)
                    }
                }
            }
        }
    }
    
    private func checkClipboardOnForeground() {
        guard autoParseEnabled else { return }
        
        // 使用 ClipboardManager 来减少系统提示
        if let clipboardText = ClipboardManager.shared.getClipboardString(),
           !clipboardText.isEmpty,
           clipboardText != lastClipboardContent {
            lastClipboardContent = clipboardText
            if DouyinService.extractURL(from: clipboardText) != nil {
                autoExtractFromClipboard(clipboardText)
            }
        }
    }
    
    private func autoExtractFromClipboard(_ text: String) {
        guard !isLoading else { return }
        
        let extractedURL = DouyinService.extractURL(from: text) ?? text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !extractedURL.isEmpty else { return }
        
        isLoading = true
        errorMessage = ""
        
        Task {
            do {
                let result = try await DouyinService.extractAudioInfo(from: extractedURL)
                
                await MainActor.run {
                    let song = Song(
                        title: result.title,
                        author: result.author,
                        audioURL: result.audioURL,
                        douyinURL: extractedURL
                    )
                    
                    playlistManager.addSong(song, toPlaylistName: result.author)
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "自动提取失败: \(error.localizedDescription)"
                    isLoading = false
                }
            }
        }
    }
}
// MARK: - 动态背景
struct AnimatedBackground: View {
    @Binding var animate: Bool
    
    var body: some View {
        ZStack {
            // 基础渐变 - 浅色背景
            AppTheme.backgroundGradient
            
            // 动态光斑 - 蓝色系
            Circle()
                .fill(AppTheme.accentColor.opacity(0.08))
                .frame(width: 300, height: 300)
                .blur(radius: 60)
                .offset(x: animate ? 100 : -100, y: animate ? -150 : -200)
                .animation(
                    .easeInOut(duration: 8).repeatForever(autoreverses: true),
                    value: animate
                )
            
            Circle()
                .fill(AppTheme.accentBlue.opacity(0.06))
                .frame(width: 250, height: 250)
                .blur(radius: 50)
                .offset(x: animate ? -80 : 120, y: animate ? 200 : 100)
                .animation(
                    .easeInOut(duration: 10).repeatForever(autoreverses: true),
                    value: animate
                )
            
            Circle()
                .fill(AppTheme.accentLightBlue.opacity(0.05))
                .frame(width: 200, height: 200)
                .blur(radius: 40)
                .offset(x: animate ? 50 : -50, y: animate ? 50 : 150)
                .animation(
                    .easeInOut(duration: 6).repeatForever(autoreverses: true),
                    value: animate
                )
        }
    }
}

// MARK: - 顶部标题
struct HeaderView: View {
    var onAboutTap: () -> Void
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("XJ Music")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(AppTheme.primaryGradient)
                
                Text("抖音音频提取播放器")
                    .font(.subheadline)
                    .foregroundColor(AppTheme.textSecondary)
            }
            
            Spacer()
            
            // 关于按钮
            Button(action: onAboutTap) {
                ZStack {
                    Circle()
                        .fill(AppTheme.glassBackground)
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(AppTheme.primaryGradient)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}

// MARK: - 输入卡片
struct InputCard: View {
    @Binding var douyinURL: String
    @Binding var isLoading: Bool
    @Binding var errorMessage: String
    @Binding var autoParseEnabled: Bool
    var onExtract: () -> Void
    var onPaste: ((String) -> Void)?
    
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            // 标题
            HStack {
                GradientIcon(systemName: "link.circle.fill", size: 20)
                Text("提取音频")
                    .font(.headline)
                    .foregroundColor(AppTheme.textPrimary)
                Spacer()
            }
            
            // 输入框
            HStack(spacing: 12) {
                Image(systemName: "link")
                    .foregroundColor(isFocused ? AppTheme.accentColor : AppTheme.textMuted)
                    .animation(.easeInOut, value: isFocused)
                
                TextField("", text: $douyinURL, prompt: Text("粘贴抖音链接...").foregroundColor(AppTheme.textMuted))
                    .foregroundColor(AppTheme.textPrimary)
                    .focused($isFocused)
                    #if os(iOS)
                    .autocapitalization(.none)
                    #endif
                    .disableAutocorrection(true)
                
                // 清空按钮
                if !douyinURL.isEmpty {
                    Button(action: { douyinURL = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(AppTheme.textMuted)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(hex: "F8FAFC"))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isFocused ? AppTheme.accentColor.opacity(0.5) : AppTheme.glassBorder, lineWidth: 1)
                    )
            )
            .animation(.easeInOut, value: isFocused)
            
            // 自动解析开关
            HStack {
                Toggle(isOn: $autoParseEnabled) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .foregroundColor(AppTheme.accentColor)
                        Text("自动解析剪贴板")
                            .font(.subheadline)
                            .foregroundColor(AppTheme.textPrimary)
                    }
                }
                .tint(AppTheme.accentColor)
            }
            .padding(.vertical, 4)
            
            // 操作按钮行
            HStack(spacing: 12) {
                // 粘贴按钮
                Button(action: pasteFromClipboard) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.clipboard")
                        Text("粘贴")
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(AppTheme.accentColor)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(AppTheme.accentColor.opacity(0.1))
                    )
                }
                
                // 清空按钮
                Button(action: { douyinURL = "" }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                        Text("清空")
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(AppTheme.textSecondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(hex: "F3F4F6"))
                    )
                }
                .opacity(douyinURL.isEmpty ? 0.5 : 1)
                .disabled(douyinURL.isEmpty)
                
                Spacer()
            }
            
            // 提取按钮
            Button(action: onExtract) {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "waveform.badge.plus")
                    }
                    Text(isLoading ? "提取中..." : "提取音频")
                        .fontWeight(.semibold)
                }
                .primaryButton(isDisabled: isLoading || douyinURL.isEmpty)
            }
            .disabled(isLoading || douyinURL.isEmpty)
            
            // 错误信息
            if !errorMessage.isEmpty {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.orange.opacity(0.1))
                )
            }
        }
        .padding(20)
        .glassCard(cornerRadius: 20)
    }
    
    private func pasteFromClipboard() {
        // 使用 ClipboardManager 来减少系统提示
        if let clipboardText = ClipboardManager.shared.getClipboardString() {
            douyinURL = clipboardText
            onPaste?(clipboardText)
            // 清除缓存，允许下次检查
            ClipboardManager.shared.clearCache()
        }
    }
}

// MARK: - 歌单列表区域
struct PlaylistsSection: View {
    @ObservedObject var playlistManager: PlaylistManager
    @ObservedObject var audioPlayer: AudioPlayerManager
    
    var body: some View {
        VStack(spacing: 16) {
            // 标题和同步状态
            HStack {
                GradientIcon(systemName: "music.note.list", size: 20)
                Text("我的歌单")
                    .font(.headline)
                    .foregroundColor(AppTheme.textPrimary)
                
                Spacer()
                
                // 同步按钮
                SyncStatusButton(playlistManager: playlistManager)
            }
            .padding(.horizontal, 4)
            
            if playlistManager.playlists.isEmpty {
                EmptyPlaylistView()
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(playlistManager.playlists) { playlist in
                        NavigationLink(destination: PlaylistDetailView(playlist: playlist, playlistManager: playlistManager, audioPlayer: audioPlayer)) {
                            PlaylistCard(playlist: playlist, audioPlayer: audioPlayer)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }
}

// MARK: - 同步状态按钮
struct SyncStatusButton: View {
    @ObservedObject var playlistManager: PlaylistManager
    @State private var isRotating = false
    
    var body: some View {
        Button(action: {
            playlistManager.syncFromServer()
        }) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 12, weight: .medium))
                    .rotationEffect(.degrees(isRotating ? 360 : 0))
                
                if playlistManager.isSyncing {
                    Text("同步中")
                        .font(.caption)
                } else if playlistManager.syncError != nil {
                    Text("重试")
                        .font(.caption)
                } else {
                    Text("已同步")
                        .font(.caption)
                }
            }
            .foregroundColor(statusColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(statusColor.opacity(0.15))
            )
        }
        .disabled(playlistManager.isSyncing)
        .onChange(of: playlistManager.isSyncing) { oldValue, newValue in
            if newValue {
                withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) {
                    isRotating = true
                }
            } else {
                withAnimation(.default) {
                    isRotating = false
                }
            }
        }
    }
    
    private var statusColor: Color {
        if playlistManager.isSyncing {
            return .blue
        } else if playlistManager.syncError != nil {
            return .orange
        } else {
            return .green
        }
    }
}

// MARK: - 空歌单视图
struct EmptyPlaylistView: View {
    @State private var animate = false
    
    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(AppTheme.glassBackground)
                    .frame(width: 100, height: 100)
                
                Image(systemName: "music.note.list")
                    .font(.system(size: 40))
                    .foregroundStyle(AppTheme.primaryGradient)
                    .scaleEffect(animate ? 1.1 : 1.0)
                    .animation(
                        .easeInOut(duration: 2).repeatForever(autoreverses: true),
                        value: animate
                    )
            }
            
            VStack(spacing: 8) {
                Text("暂无歌单")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundColor(AppTheme.textPrimary)
                
                Text("粘贴抖音链接，开始提取音频吧！")
                    .font(.subheadline)
                    .foregroundColor(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .glassCard(cornerRadius: 20)
        .onAppear { animate = true }
    }
}

// MARK: - 歌单卡片
struct PlaylistCard: View {
    let playlist: Playlist
    @ObservedObject var audioPlayer: AudioPlayerManager
    
    private var isCurrentPlaylist: Bool {
        playlist.songs.contains { $0.id == audioPlayer.currentSong?.id }
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // 封面图标
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        isCurrentPlaylist ? 
                            AppTheme.primaryGradient : 
                            LinearGradient(colors: [Color.white.opacity(0.1), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 56, height: 56)
                
                if isCurrentPlaylist && audioPlayer.isPlaying {
                    AnimatedMusicIcon(isPlaying: true)
                } else {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 22))
                        .foregroundColor(isCurrentPlaylist ? .white : AppTheme.textSecondary)
                }
            }
            
            // 歌单信息
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.name)
                    .font(.headline)
                    .foregroundColor(AppTheme.textPrimary)
                    .lineLimit(1)
                
                Text("\(playlist.songs.count) 首歌曲")
                    .font(.subheadline)
                    .foregroundColor(AppTheme.textSecondary)
            }
            
            Spacer()
            
            // 箭头
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(AppTheme.textMuted)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(AppTheme.glassBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(isCurrentPlaylist ? AppTheme.accentColor.opacity(0.3) : AppTheme.glassBorder, lineWidth: 1)
                )
        )
    }
}

// MARK: - 迷你播放器
struct MiniPlayerView: View {
    @ObservedObject var audioPlayer: AudioPlayerManager
    @Binding var showFullPlayer: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // 进度条
            GradientProgressBar(progress: audioPlayer.duration > 0 ? audioPlayer.currentTime / audioPlayer.duration : 0, height: 3)
            
            HStack(spacing: 16) {
                // 歌曲信息（点击展开）
                Button(action: { showFullPlayer = true }) {
                    HStack(spacing: 12) {
                        // 封面
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(AppTheme.primaryGradient)
                                .frame(width: 48, height: 48)
                            
                            if audioPlayer.isPlaying {
                                AnimatedMusicIcon(isPlaying: true)
                            } else {
                                Image(systemName: "music.note")
                                    .foregroundColor(.white)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text(audioPlayer.currentSong?.title ?? "未知")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(AppTheme.textPrimary)
                                .lineLimit(1)
                            
                            Text(audioPlayer.currentSong?.author ?? "未知")
                                .font(.caption)
                                .foregroundColor(AppTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
                
                Spacer()
                
                // 控制按钮
                HStack(spacing: 8) {
                    // 上一首
                    PlayerButton(systemName: "backward.fill", size: 16) {
                        audioPlayer.playPrevious()
                    }
                    
                    // 播放/暂停
                    PlayerButton(
                        systemName: audioPlayer.isPlaying ? "pause.fill" : "play.fill",
                        size: 22,
                        isPrimary: true
                    ) {
                        if audioPlayer.isPlaying {
                            audioPlayer.pause()
                        } else {
                            audioPlayer.resume()
                        }
                    }
                    
                    // 下一首
                    PlayerButton(systemName: "forward.fill", size: 16) {
                        audioPlayer.playNext()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                Rectangle()
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: -5)
            )
        }
    }
}

// MARK: - 播放器按钮
struct PlayerButton: View {
    let systemName: String
    var size: CGFloat = 20
    var isPrimary: Bool = false
    var action: () -> Void
    
    var body: some View {
        Button(action: action) {
            ZStack {
                if isPrimary {
                    Circle()
                        .fill(AppTheme.primaryGradient)
                        .frame(width: 44, height: 44)
                }
                
                Image(systemName: systemName)
                    .font(.system(size: size, weight: .semibold))
                    .foregroundColor(isPrimary ? .white : AppTheme.textPrimary)
            }
            .frame(width: isPrimary ? 44 : 36, height: isPrimary ? 44 : 36)
        }
    }
}

// MARK: - 全屏播放器
struct FullPlayerView: View {
    @ObservedObject var audioPlayer: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss
    @State private var albumRotation: Double = 0
    
    var body: some View {
        ZStack {
            // 背景 - 蓝白渐变
            LinearGradient(
                colors: [Color(hex: "EBF4FF"), Color(hex: "F0F4F8"), Color.white],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // 模糊光斑
            Circle()
                .fill(AppTheme.accentColor.opacity(0.15))
                .frame(width: 300, height: 300)
                .blur(radius: 80)
                .offset(y: -100)
            
            VStack(spacing: 32) {
                // 关闭按钮
                HStack {
                    Button(action: { dismiss() }) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(width: 44, height: 44)
                    }
                    Spacer()
                    
                    // 播放模式
                    Button(action: { audioPlayer.togglePlayMode() }) {
                        Image(systemName: audioPlayer.playMode.icon)
                            .font(.system(size: 18))
                            .foregroundColor(AppTheme.accentColor)
                            .frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal)
                
                Spacer()
                
                // 唱片封面
                ZStack {
                    // 唱片背景
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [AppTheme.accentColor.opacity(0.2), .clear],
                                center: .center,
                                startRadius: 0,
                                endRadius: 160
                            )
                        )
                        .frame(width: 320, height: 320)
                    
                    // 唱片
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "2E6DA4"), Color(hex: "357ABD")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 260, height: 260)
                            .shadow(color: AppTheme.accentColor.opacity(0.3), radius: 30, x: 0, y: 15)
                        
                        // 唱片纹理
                        ForEach(0..<5, id: \.self) { i in
                            Circle()
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                .frame(width: CGFloat(60 + i * 40), height: CGFloat(60 + i * 40))
                        }
                        
                        // 中心
                        Circle()
                            .fill(Color.white)
                            .frame(width: 80, height: 80)
                        
                        Circle()
                            .fill(AppTheme.primaryGradient)
                            .frame(width: 60, height: 60)
                        
                        Circle()
                            .fill(Color.white)
                            .frame(width: 16, height: 16)
                    }
                    .rotationEffect(.degrees(albumRotation))
                    .animation(
                        audioPlayer.isPlaying ? 
                            .linear(duration: 10).repeatForever(autoreverses: false) : 
                            .default,
                        value: audioPlayer.isPlaying
                    )
                    .onAppear {
                        if audioPlayer.isPlaying {
                            albumRotation = 360
                        }
                    }
                    .onChange(of: audioPlayer.isPlaying) { oldValue, playing in
                        if playing {
                            albumRotation += 360
                        }
                    }
                }
                
                Spacer()
                
                // 歌曲信息
                VStack(spacing: 8) {
                    Text(audioPlayer.currentSong?.title ?? "未知歌曲")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(1)
                    
                    Text(audioPlayer.currentSong?.author ?? "未知作者")
                        .font(.subheadline)
                        .foregroundColor(AppTheme.textSecondary)
                }
                .padding(.horizontal, 32)
                
                // 进度条
                VStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { audioPlayer.currentTime },
                            set: { audioPlayer.seek(to: $0) }
                        ),
                        in: 0...max(audioPlayer.duration, 1)
                    )
                    .accentColor(AppTheme.accentColor)
                    
                    HStack {
                        Text(formatTime(audioPlayer.currentTime))
                            .font(.caption)
                            .foregroundColor(AppTheme.textMuted)
                        Spacer()
                        Text(formatTime(audioPlayer.duration))
                            .font(.caption)
                            .foregroundColor(AppTheme.textMuted)
                    }
                }
                .padding(.horizontal, 32)
                
                // 控制按钮
                HStack(spacing: 40) {
                    Button(action: { audioPlayer.playPrevious() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 28))
                            .foregroundColor(AppTheme.textPrimary)
                    }
                    
                    Button(action: {
                        if audioPlayer.isPlaying {
                            audioPlayer.pause()
                        } else {
                            audioPlayer.resume()
                        }
                    }) {
                        ZStack {
                            Circle()
                                .fill(AppTheme.primaryGradient)
                                .frame(width: 72, height: 72)
                                .shadow(color: AppTheme.accentColor.opacity(0.35), radius: 16, x: 0, y: 8)
                            
                            Image(systemName: audioPlayer.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.white)
                        }
                    }
                    
                    Button(action: { audioPlayer.playNext() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 28))
                            .foregroundColor(AppTheme.textPrimary)
                    }
                }
                .padding(.vertical, 20)
                
                // 底部留白
                Spacer()
                    .frame(height: 40)
            }
        }
        .presentationDragIndicator(.visible)
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - 歌单详情视图
struct PlaylistDetailView: View {
    let playlist: Playlist
    @ObservedObject var playlistManager: PlaylistManager
    @ObservedObject var audioPlayer: AudioPlayerManager
    @State private var showingDeleteAlert = false
    @State private var songToDelete: Song?
    @Environment(\.dismiss) private var dismiss
    
    private var currentPlaylist: Playlist? {
        playlistManager.playlists.first { $0.id == playlist.id }
    }
    
    var body: some View {
        ZStack {
            // 背景
            AppTheme.backgroundGradient
                .ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 20) {
                    // 歌单头部
                    PlaylistHeader(playlist: currentPlaylist ?? playlist, songCount: currentPlaylist?.songs.count ?? 0)
                    
                    // 歌曲列表
                    let songs = currentPlaylist?.songs ?? []
                    if songs.isEmpty {
                        EmptySongView()
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                                SongRow(
                                    song: song,
                                    index: index + 1,
                                    isPlaying: audioPlayer.currentSong?.id == song.id && audioPlayer.isPlaying,
                                    isCurrent: audioPlayer.currentSong?.id == song.id,
                                    onPlay: { audioPlayer.play(song, fromPlaylist: songs) },
                                    onCopy: { copySongURL(song) },
                                    onDelete: {
                                        songToDelete = song
                                        showingDeleteAlert = true
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, audioPlayer.currentSong != nil ? 100 : 20)
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(currentPlaylist?.name ?? playlist.name)
                    .font(.headline)
                    .foregroundColor(AppTheme.textPrimary)
            }
        }
        #if os(iOS)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        #endif
        .alert("删除歌曲", isPresented: $showingDeleteAlert) {
            Button("取消", role: .cancel) { }
            Button("删除", role: .destructive) {
                if let song = songToDelete {
                    playlistManager.deleteSong(song, fromPlaylist: playlist)
                }
            }
        } message: {
            Text("确定要删除这首歌曲吗？")
        }
    }
    
    private func copySongURL(_ song: Song) {
        #if canImport(UIKit)
        UIPasteboard.general.string = song.audioURL
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(song.audioURL, forType: .string)
        #endif
    }
}

// MARK: - 歌单头部
struct PlaylistHeader: View {
    let playlist: Playlist
    let songCount: Int
    
    var body: some View {
        VStack(spacing: 16) {
            // 封面
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(AppTheme.primaryGradient)
                    .frame(width: 140, height: 140)
                    .shadow(color: AppTheme.accentColor.opacity(0.4), radius: 20, x: 0, y: 10)
                
                Image(systemName: "music.note.list")
                    .font(.system(size: 50))
                    .foregroundColor(.white)
            }
            
            Text(playlist.name)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(AppTheme.textPrimary)
            
            Text("\(songCount) 首歌曲")
                .font(.subheadline)
                .foregroundColor(AppTheme.textSecondary)
        }
        .padding(.top, 20)
        .padding(.bottom, 10)
    }
}

// MARK: - 空歌曲视图
struct EmptySongView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundStyle(AppTheme.primaryGradient)
            
            Text("暂无歌曲")
                .font(.headline)
                .foregroundColor(AppTheme.textPrimary)
            
            Text("提取抖音视频音频后会显示在这里")
                .font(.subheadline)
                .foregroundColor(AppTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .padding(.horizontal, 16)
        .glassCard(cornerRadius: 20)
        .padding(.horizontal, 16)
    }
}

// MARK: - 歌曲行
struct SongRow: View {
    let song: Song
    let index: Int
    let isPlaying: Bool
    let isCurrent: Bool
    let onPlay: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 14) {
            // 序号或播放动画
            ZStack {
                if isPlaying {
                    AnimatedMusicIcon(isPlaying: true)
                } else if isCurrent {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(AppTheme.primaryGradient)
                } else {
                    Text("\(index)")
                        .font(.subheadline)
                        .foregroundColor(AppTheme.textMuted)
                }
            }
            .frame(width: 24)
            
            // 歌曲信息
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(isCurrent ? AppTheme.accentColor : AppTheme.textPrimary)
                    .lineLimit(1)
                
                Text(song.author)
                    .font(.caption)
                    .foregroundColor(AppTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            // 操作按钮
            HStack(spacing: 4) {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 14))
                        .foregroundColor(AppTheme.textSecondary)
                        .frame(width: 36, height: 36)
                }
                
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .foregroundColor(.red.opacity(0.8))
                        .frame(width: 36, height: 36)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(isCurrent ? AppTheme.accentColor.opacity(0.1) : AppTheme.glassBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(isCurrent ? AppTheme.accentColor.opacity(0.3) : AppTheme.glassBorder, lineWidth: 1)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
    }
}

// MARK: - 关于页面
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        #if os(iOS)
        NavigationView {
            ZStack {
                // 背景
                AppTheme.backgroundGradient
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 32) {
                        // Logo
                        ZStack {
                            Circle()
                                .fill(AppTheme.primaryGradient)
                                .frame(width: 120, height: 120)
                                .shadow(color: AppTheme.accentColor.opacity(0.3), radius: 20, x: 0, y: 10)
                            
                            Image(systemName: "waveform.circle.fill")
                                .font(.system(size: 60))
                                .foregroundColor(.white)
                        }
                        .padding(.top, 40)
                        
                        // 应用名称
                        Text("XJ Music")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.primaryGradient)
                        
                        // 版本信息
                        Text("版本 1.0.0")
                            .font(.subheadline)
                            .foregroundColor(AppTheme.textSecondary)
                        
                        // 信息卡片
                        VStack(spacing: 20) {
                            InfoRow(icon: "person.fill", title: "作者", value: "小杰呀呼")
                            
                            Divider()
                                .background(AppTheme.glassBorder)
                            
                            InfoRow(icon: "music.note", title: "功能", value: "抖音音频提取与播放")
                            
                            Divider()
                                .background(AppTheme.glassBorder)
                            
                            InfoRow(icon: "heart.fill", title: "感谢使用", value: "希望你喜欢这个应用")
                        }
                        .padding(24)
                        .glassCard(cornerRadius: 20)
                        .padding(.horizontal, 20)
                        
                        // 功能说明
                        VStack(alignment: .leading, spacing: 16) {
                            Text("功能特点")
                                .font(.headline)
                                .foregroundColor(AppTheme.textPrimary)
                            
                            FeatureItem(icon: "link", text: "支持抖音短链接提取")
                            FeatureItem(icon: "music.note.list", text: "自动创建歌单管理")
                            FeatureItem(icon: "play.circle.fill", text: "流畅的音乐播放体验")
                            FeatureItem(icon: "arrow.triangle.2.circlepath", text: "云端同步歌单数据")
                        }
                        .padding(24)
                        .glassCard(cornerRadius: 20)
                        .padding(.horizontal, 20)
                        
                        // 底部留白
                        Spacer()
                            .frame(height: 40)
                    }
                }
            }
            .navigationTitle("关于")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(AppTheme.textSecondary)
                    }
                }
            }
        }
        #else
        ZStack {
            // 背景
            AppTheme.backgroundGradient
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // 顶部工具行（标题 + 关闭按钮）
                HStack {
                    Text("关于 XJ Music")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundColor(AppTheme.textPrimary)
                    
                    Spacer()
                    
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 8)
                
                ScrollView {
                    VStack(spacing: 32) {
                        // Logo
                        ZStack {
                            Circle()
                                .fill(AppTheme.primaryGradient)
                                .frame(width: 120, height: 120)
                                .shadow(color: AppTheme.accentColor.opacity(0.3), radius: 20, x: 0, y: 10)
                            
                            Image(systemName: "waveform.circle.fill")
                                .font(.system(size: 60))
                                .foregroundColor(.white)
                        }
                        .padding(.top, 24)
                        
                        // 应用名称
                        Text("XJ Music")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.primaryGradient)
                        
                        // 版本信息
                        Text("版本 1.0.0")
                            .font(.subheadline)
                            .foregroundColor(AppTheme.textSecondary)
                        
                        // 信息卡片
                        VStack(spacing: 20) {
                            InfoRow(icon: "person.fill", title: "作者", value: "小杰呀呼")
                            
                            Divider()
                                .background(AppTheme.glassBorder)
                            
                            InfoRow(icon: "music.note", title: "功能", value: "抖音音频提取与播放")
                            
                            Divider()
                                .background(AppTheme.glassBorder)
                            
                            InfoRow(icon: "heart.fill", title: "感谢使用", value: "希望你喜欢这个应用")
                        }
                        .padding(24)
                        .glassCard(cornerRadius: 20)
                        .frame(maxWidth: 480)
                        
                        // 功能说明
                        VStack(alignment: .leading, spacing: 16) {
                            Text("功能特点")
                                .font(.headline)
                                .foregroundColor(AppTheme.textPrimary)
                            
                            FeatureItem(icon: "link", text: "支持抖音短链接提取")
                            FeatureItem(icon: "music.note.list", text: "自动创建歌单管理")
                            FeatureItem(icon: "play.circle.fill", text: "流畅的音乐播放体验")
                            FeatureItem(icon: "arrow.triangle.2.circlepath", text: "云端同步歌单数据")
                        }
                        .padding(24)
                        .glassCard(cornerRadius: 20)
                        .frame(maxWidth: 480)
                        
                        Spacer()
                            .frame(height: 24)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
        }
        .frame(minWidth: 520, minHeight: 520)
        #endif
    }
}

// MARK: - 信息行
struct InfoRow: View {
    let icon: String
    let title: String
    let value: String
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(AppTheme.primaryGradient)
                .frame(width: 32)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption)
                    .foregroundColor(AppTheme.textSecondary)
                
                Text(value)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(AppTheme.textPrimary)
            }
            
            Spacer()
        }
    }
}

// MARK: - 功能项
struct FeatureItem: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(AppTheme.primaryGradient)
                .frame(width: 24)
            
            Text(text)
                .font(.subheadline)
                .foregroundColor(AppTheme.textPrimary)
            
            Spacer()
        }
    }
}

// MARK: - Preview
#Preview {
    ContentView()
}
