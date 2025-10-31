//
//  AnimatedButton.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/3/19.
//  Copyright © 2025 Tim. All rights reserved.
//
import SwiftUI
struct AnimatedButton: View {
    struct Config: Equatable {
        var title: String
        var foregroundColor: Color
        var background: Color
        var symbolImage: String?
        var hPadding: CGFloat = 15
        var vPadding: CGFloat = 10
        var animation: Animation = .easeInOut(duration: 0.25)
    }
    
    var config: Config
    var onTap:() -> ()
    var shape: AnyShape = .init(.capsule)
    @State private var isLoading: Bool = false
    var body: some View {
        Button {
            onTap()
        } label: {
            HStack(spacing: 10) {
                if let symbolImage = config.symbolImage{
                    Image(systemName: symbolImage)
                        .font(.title3)
                        .transition(.blurReplace)
                }else{
                    Spinner(tint: config.foregroundColor, lineWidth: 4)
                        .frame(width: 20, height: 20)
                        .transition(.blurReplace)
                }
                
                Text(config.title)
                    .contentTransition(.interpolate)
                    .fontWeight(.semibold)
            }
            .padding(.horizontal, config.hPadding)
            .padding(.vertical, config.vPadding)
            .foregroundStyle(config.foregroundColor)
            .background(config.background.gradient)
            .clipShape(shape)
            .contentShape(shape)
        }
        .disabled(isLoading)
        .buttonStyle(ScaleButtonStyle())
        .animation(config.animation, value: config)
        .animation(config.animation, value: isLoading)
    }
}
fileprivate struct ScaleButtonStyle: ButtonStyle{
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .animation(.linear(duration: 0.2)) {
                $0.scaleEffect(configuration.isPressed ? 0.9 : 1)
            }
    }
}
