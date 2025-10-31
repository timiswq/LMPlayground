//
//  TransactionState.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/3/28.
//  Copyright © 2025 Tim. All rights reserved.
//
import SwiftUI

public enum TransactionState: String {
    case noImage = "缺少图片"
    case idle = "图片分析"
    case ocring = "OCR分析"
    case analyzing = "描述图片中"
    case llmProcessing = "大模型分析"
    case vlmProcessing = "视觉模型分析"
    case processing = "关键词分析中"
    case completed = "完成"
    case failed = "出错了"
    case loading = "图片载入中"
    var color: Color {
        switch self {
        case .idle:
            return .black
        case .ocring, .analyzing, .vlmProcessing, .llmProcessing:
            return .blue
        case .processing:
            return Color(red: 0.8, green: 0.35, blue: 0.2)
        case .completed:
            return .green
        case .failed:
            return .red
        case .noImage:
            return .gray
        case .loading:
            return .black
        }
    }
    
    var image: String? {
        switch self {
        case .idle: "stethoscope"
        case .loading: nil
        case .analyzing: nil
        case .processing, .llmProcessing, .vlmProcessing: nil
        case .completed: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .noImage: "xmark.circle.fill"
        case .ocring: nil
        }
    }
}

