//
//  Theme.swift
//  Xjmusic
//
//  Created by xiaojie on 2025/12/17.
//

import SwiftUI

// MARK: - 主题颜色 (蓝白主题)
struct AppTheme {
    // 主色调 - 蓝色渐变
    static let primaryGradient = LinearGradient(
        colors: [Color(hex: "4A90E2"), Color(hex: "357ABD"), Color(hex: "2E6DA4")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    
    // 次要渐变
    static let secondaryGradient = LinearGradient(
        colors: [Color(hex: "5DA3FA"), Color(hex: "4A90E2")],
        startPoint: .leading,
        endPoint: .trailing
    )
    
    // 背景渐变 - 浅色背景
    static let backgroundGradient = LinearGradient(
        colors: [Color(hex: "F0F4F8"), Color(hex: "E8EEF5"), Color(hex: "FFFFFF")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    
    // 卡片背景
    static let cardBackground = Color.white.opacity(0.95)
    static let cardBackgroundSolid = Color.white
    
    // 强调色 - 蓝色系
    static let accentColor = Color(hex: "4A90E2")
    static let accentBlue = Color(hex: "357ABD")
    static let accentLightBlue = Color(hex: "5DA3FA")
    
    // 文字颜色
    static let textPrimary = Color(hex: "1A1A2E")
    static let textSecondary = Color(hex: "6B7280")
    static let textMuted = Color(hex: "9CA3AF")
    
    // 玻璃效果背景
    static let glassBackground = Color.white.opacity(0.85)
    static let glassBorder = Color(hex: "E5E7EB")
}

// MARK: - Color Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - 自定义视图修饰符
struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(AppTheme.glassBackground)
                    .shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(AppTheme.glassBorder, lineWidth: 1)
            )
    }
}

struct PrimaryButtonModifier: ViewModifier {
    var isDisabled: Bool = false
    
    func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                Group {
                    if isDisabled {
                        Color.gray.opacity(0.4)
                    } else {
                        AppTheme.primaryGradient
                    }
                }
            )
            .cornerRadius(16)
            .shadow(color: isDisabled ? .clear : AppTheme.accentColor.opacity(0.3), radius: 12, x: 0, y: 6)
    }
}

struct FloatingCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(AppTheme.cardBackground)
                    .shadow(color: Color.black.opacity(0.1), radius: 20, x: 0, y: 10)
            )
    }
}

// MARK: - View Extensions
extension View {
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
    
    func primaryButton(isDisabled: Bool = false) -> some View {
        modifier(PrimaryButtonModifier(isDisabled: isDisabled))
    }
    
    func floatingCard() -> some View {
        modifier(FloatingCardModifier())
    }
}

// MARK: - 自定义组件
struct GradientIcon: View {
    let systemName: String
    var size: CGFloat = 24
    
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(AppTheme.primaryGradient)
    }
}

struct AnimatedMusicIcon: View {
    let isPlaying: Bool
    @State private var animationAmount: CGFloat = 0
    
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(AppTheme.primaryGradient)
                    .frame(width: 4, height: isPlaying ? 12 + CGFloat.random(in: 0...8) : 6)
                    .animation(
                        isPlaying ? 
                            .easeInOut(duration: 0.3 + Double(index) * 0.1)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.1) :
                            .default,
                        value: isPlaying
                    )
            }
        }
        .frame(width: 20, height: 20)
    }
}

// MARK: - 进度条组件
struct GradientProgressBar: View {
    var progress: Double
    var height: CGFloat = 4
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // 背景
                Capsule()
                    .fill(Color(hex: "E5E7EB"))
                    .frame(height: height)
                
                // 进度
                Capsule()
                    .fill(AppTheme.primaryGradient)
                    .frame(width: max(0, geometry.size.width * CGFloat(progress)), height: height)
                    .animation(.linear(duration: 0.1), value: progress)
            }
        }
        .frame(height: height)
    }
}
