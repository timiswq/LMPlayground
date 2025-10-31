//
//  Services4Events.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/6/4.
//  Copyright © 2025 Tim. All rights reserved.
//

import MKCoreTypes
import MKServiceKit
import EventKit
import AppKit

extension ServiceKit{
    @discardableResult
    func addReminder(title: String, dueDate: Date) async throws -> String{
        let eventStore = EKEventStore()

        // 1. 请求权限
        guard try await eventStore.requestFullAccessToReminders() else{
            throw MOError("用户没有授权写入提醒")
        }
        guard let calendar = eventStore.defaultCalendarForNewReminders() else {
            throw MOError("错误：找不到可用的提醒事项日历（可能是用户未启用提醒应用）")
        }
        
        // 2. 创建提醒
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        reminder.calendar = calendar
        
        // 3. 设置提醒时间（可选）
        let dueComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: dueDate)
        reminder.dueDateComponents = dueComponents

        // 4. 保存提醒
        try eventStore.save(reminder, commit: true)
        MOLog("提醒已添加: \(title)")
        MOLog("提醒ID: \(reminder.calendarItemIdentifier)")
        return reminder.calendarItemIdentifier
    }
    
    /// 从文本中提取所有明确指定的、晚于参考日期的未来日期。
    ///
    /// 此函数会先规范化文本中的日期范围表示（如 "4.25-5.11" -> "4月25日至5月11日"），
    /// 然后使用 `NSDataDetector` 查找日期，并过滤掉仅包含时间或早于参考日期的结果。
    ///
    /// - Parameters:
    ///   - text: 需要提取日期的源文本。
    ///   - referenceDate: 用于比较的参考日期，通常是文本创建日期或当前日期。
    /// - Returns: 一个包含所有符合条件的未来日期的数组，按时间降序排列。
    func extractExplicitFutureDates(from text: String, referenceDate: Date) -> [Date] {
        var uniqueFutureDates: Set<Date> = []
        
        // 1. 规范化文本中的日期范围格式
        let normalizedText = normalizeDateRanges(in: text)
        MOLog("规范化日期范围后的文本：\n\(normalizedText)")
        
        // 2. 初始化日期检测器
        let types: NSTextCheckingResult.CheckingType = [.date]
        guard let dateDetector = try? NSDataDetector(types: types.rawValue) else {
            MOError("无法初始化日期检测器 NSDataDetector。")
            return []
        }
        
        // 3. 创建一个日期格式化器供日志输出使用
        let dateFormatter = DateFormatter()
        dateFormatter.timeZone = .current // 使用当前时区
        dateFormatter.locale = .current   // 使用当前区域设置
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        
        // 4. 在规范化后的文本中查找日期匹配项
        let range = NSRange(normalizedText.startIndex..<normalizedText.endIndex, in: normalizedText)
        dateDetector.enumerateMatches(in: normalizedText, options: [], range: range) { (match, _, _) in
            guard let detectedDate = match?.date, let matchRange = match?.range else {
                return // 没有找到有效日期或范围
            }
            
            // 提取匹配到的原始文本片段
            let startIndex = normalizedText.index(normalizedText.startIndex, offsetBy: matchRange.location)
            let endIndex = normalizedText.index(startIndex, offsetBy: matchRange.length)
            let matchedSubstring = String(normalizedText[startIndex..<endIndex])
            
            let formattedDateString = dateFormatter.string(from: detectedDate)
            MOLog("检测到日期文本：'\(matchedSubstring)' -> 解析为：\(formattedDateString)")
            
            // 5. 校验日期是否满足条件：
            //    a) 必须是明确的日期（包含年月日等信息，不仅仅是时间）
            //    b) 必须晚于参考日期 (通常是现在)
            if isExplicitDateMention(in: matchedSubstring) && detectedDate > referenceDate {
                uniqueFutureDates.insert(detectedDate)
                MOLog(" -> 符合条件：明确的未来日期，已添加。")
            } else if !isExplicitDateMention(in: matchedSubstring) {
                MOLog(" -> 不符合条件：不是明确的日期（可能仅时间）。")
            } else {
                MOLog(" -> 不符合条件：是过去或参考日期当天的时间。")
            }
        }
        
        // 6. 对结果进行排序并返回
        let sortedDates = uniqueFutureDates.sorted(by: >) // 按降序排列
        MOLog("提取到的有效未来日期数量：\(sortedDates.count)")
        return sortedDates
    }
    
    /// 规范化文本中独立存在的 "M.d-M.d" 或 "MM.dd-MM.dd" 格式的日期范围。
    ///
    /// 将其替换为更自然的 "M月d日至M月d日" 格式，前提是日期数值有效（月1-12，日1-31）
    /// 且该格式前后没有紧邻数字、点号或字母。
    ///
    /// 例如:
    /// "活动时间是 4.25-5.11 期间" -> "活动时间是 4月25日至5月11日 期间"
    /// "日期: 06.15-06.20" -> "日期: 06月15日至06月20日"
    /// "无效: 13.01-14.35" -> "无效: 13.01-14.35" (数值无效，不替换)
    /// "版本: 1.0-2.0" -> "版本: 1.0-2.0" (前后有数字/点号，不匹配，不替换)
    ///
    /// - Parameter text: 输入字符串。
    /// - Returns: 经过日期范围规范化处理后的字符串。
    private func normalizeDateRanges(in text: String) -> String {
        // 正则表达式：匹配独立的 M.d-M.d 或 MM.dd-MM.dd 格式
        // (?<!\d|\.) : 前面不能是数字或点
        // (\d{1,2})\.(\d{1,2}) : 捕获 月.日 (组 1, 2)
        // - : 连接符
        // (\d{1,2})\.(\d{1,2}) : 捕获 月.日 (组 3, 4)
        // (?!\w) : 后面不能是字母、数字或下划线
        let pattern = #"(?<!\d|\.)(\d{1,2})\.(\d{1,2})-(\d{1,2})\.(\d{1,2})(?!\w)"#
        let originalNSString = text as NSString
        let mutableString = NSMutableString(string: text)
        
        do {
            let regex = try NSRegularExpression(pattern: pattern, options: [])
            let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: originalNSString.length))
            
            // 从后往前替换，避免影响未处理匹配项的范围
            for match in matches.reversed() {
                // 提取捕获组内容
                guard let month1Range = Range(match.range(at: 1), in: text),
                      let day1Range = Range(match.range(at: 2), in: text),
                      let month2Range = Range(match.range(at: 3), in: text),
                      let day2Range = Range(match.range(at: 4), in: text) else {
                    continue // 捕获组不完整，跳过
                }
                
                let month1Str = String(text[month1Range])
                let day1Str = String(text[day1Range])
                let month2Str = String(text[month2Range])
                let day2Str = String(text[day2Range])
                
                // 校验日期数值有效性
                if let month1 = Int(month1Str), let day1 = Int(day1Str),
                   let month2 = Int(month2Str), let day2 = Int(day2Str),
                   isValidDateComponent(month: month1) && isValidDateComponent(day: day1) &&
                    isValidDateComponent(month: month2) && isValidDateComponent(day: day2) {
                    
                    // 构建替换字符串："M月d日至M月d日"
                    let replacementString = "\(month1Str)月\(day1Str)日至\(month2Str)月\(day2Str)日"
                    // 执行替换
                    mutableString.replaceCharacters(in: match.range(at: 0), with: replacementString)
                    MOLog("规范化日期范围：'\(originalNSString.substring(with: match.range(at: 0)))' -> '\(replacementString)'")
                } else {
                    MOLog("日期范围数值无效，跳过规范化：'\(originalNSString.substring(with: match.range(at: 0)))'")
                }
            }
        } catch {
            MOError("创建或执行日期范围规范化正则表达式时出错: \(error)")
            return text // 正则表达式出错则返回原文本
        }
        
        return mutableString as String
    }
    
    /// 检查给定的月份或日期数值是否在基本有效范围内。
    /// (月: 1-12, 日: 1-31，未考虑具体月份天数)
    private func isValidDateComponent(month: Int? = nil, day: Int? = nil) -> Bool {
        if let m = month {
            return m >= 1 && m <= 12
        }
        if let d = day {
            return d >= 1 && d <= 31 // 简化校验
        }
        return false
    }
    
    
    /// 判断给定的文本片段是否包含明确的日期信息（年、月、日等），而不仅仅是时间。
    ///
    /// 用于过滤掉 `NSDataDetector` 可能匹配到的纯时间字符串（如 "下午3点"）。
    ///
    /// - Parameter matchedText: `NSDataDetector` 匹配到的文本片段。
    /// - Returns: 如果文本片段包含明确日期信息，则返回 `true`；否则返回 `false`。
    private func isExplicitDateMention(in matchedText: String) -> Bool {
        // 包含明确日期指示的模式列表
        // 这些模式旨在识别包含年、月、日或特定日期词语（如"今天"、"明天"）的文本
        let explicitPatterns = [
            #"\d{4}年\d{1,2}月\d{1,2}日"#,               // 2024年4月25日
            #"\d{1,2}月\d{1,2}日"#,                     // 4月25日
            #"\d{4}-\d{1,2}-\d{1,2}"#,                 // 2024-04-25
            #"\b\d{1,2}\.\d{1,2}\b"#,                  // 04.25 或 2.24
            #"\b\d{1,2}/\d{1,2}\b"#,                   // 04/25
            #"\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*[\s.,]+(\d{1,2})(?:,)?[\s.,]*(\d{4})?"#  // April 25, Apr 25, Apr 25 2024
        ]
        
        for pattern in explicitPatterns {
            // 使用不区分大小写的正则匹配
            if matchedText.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                return true // 找到任何一个明确日期模式即返回 true
            }
        }
        
        // 如果以上模式都未匹配，则认为不是明确的日期提及
        return false
    }
    
    /// 辅助函数：格式化日期以便日志输出。
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z" // 包含时区信息
        formatter.locale = Locale(identifier: "zh_CN") // 使用中文区域设置
        return formatter.string(from: date)
    }
}
