//
//  ImageSet.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/4/17.
//  Copyright © 2025 Tim. All rights reserved.
//
import SwiftData
import Foundation
import MKCoreTypes

enum DataSetResultType: String {
    //将结果存到Json文件中
    case json
    //将结果以文件夹的方式分类
    case folder
}

/// 表示一个图像分类标签及其相关信息
@Model
class ImageSet {
    @Attribute(.unique)
    var setId = UUID()
    
    var title: String
    var folderURL: URL?
    var additionPrompt: String = ""
    var output: String = DataSetResultType.folder.rawValue
    var labels: [ImageClassifierLabel]
    var timestamp: Date = Date.now
    
    init(title: String, folderURL: URL, labels: [ImageClassifierLabel], additionPrompt: String, output: DataSetResultType) {
        self.folderURL = folderURL
        self.labels = labels
        self.additionPrompt = additionPrompt
        self.output = output.rawValue
        self.title = title
    }
    ///生成默认的数据
    init(){
        let label1 = ImageClassifierLabel(label: "聊天记录",
                                          definition: "图像中出现社交软件中用户之间的对话内容。",
                                          criteria: """
                                 图中含有对话气泡（左右分布、颜色区分等）
                                 出现用户头像、昵称与消息排列
                                 消息条目之间有明显的时间戳
                                 存在微信、iMessage、Telegram 等聊天应用界面
                                 文本交替出现，表现为双向会话结构
                                 """)
        let label2 =  ImageClassifierLabel(label: "非聊天记录",
                                           definition: "图像中不含任何聊天内容，通常为网页、系统界面、图片等其他类型的内容。",
                                           criteria: """
                                         图中为网页、设置界面、地图、图片等非对话内容
                                         存在文本但未构成双向会话
                                         无对话气泡、时间戳、消息排列结构
                                         无法确定是否为聊天记录的图片
                                         """)
        let labs = [label1, label2]
        self.labels = labs
        self.title = labs.map({$0.label}).joined(separator: "&")
        self.additionPrompt = """
- 请优先以结构特征为判断依据（如消息条、头像气泡）而非仅靠文字关键词。
- 若图像模糊不清，无法明确判断为“聊天记录”，则默认返回 `["非聊天记录"]`。
- 若图像可能来自聊天App但内容为非聊天信息（如朋友圈、公众号文章等），也应判定为 `["非聊天记录"]`。
"""
        self.output = DataSetResultType.folder.rawValue
    }
    
    // MARK: - 辅助函数
    /// 根据提供的分类数据和附加要求生成提示词字符串
    /// - Parameters:
    ///   - categories: Category 对象数组
    ///   - additionalRequirements: 用户输入的附加判断要求字符串
    /// - Returns: 生成的提示词字符串，如果无法生成则返回错误信息
    @Transient
    var generatePrompt: String {
        // 再次确认只处理标签名有效的分类
        let validCategories = labels.filter { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        
        // 如果没有有效的分类，返回错误
        guard !validCategories.isEmpty else {
            return "错误：没有提供有效的分类标签。"
        }
        var promptIndex = 1
        // 提示词的固定开头部分
        var prompt = """
        你是一个专注于图像分类的视觉大模型。用户将上传一张截图或照片，请你根据图像内容判断该图片属于下列哪一类，并按照要求返回结果。
        
        请严格遵守以下规则进行判断和输出：
        
        ## \(promptIndex). 输出格式要求
        仅输出下列分类标签中的一个，格式为数组，例如：["标签名称"]
        不要包含任何解释、理由或额外文本，只返回数组结果。
        """
        promptIndex += 1
        // 为每个有效分类添加定义和判断依据部分
        for (index, category) in validCategories.enumerated() {
            // 解析判断标准：按换行符分割，去除空白行和首尾空格
            let validCriteria = category.criteria
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            
            // 将有效的判断标准格式化为列表字符串
            let criteriaString = validCriteria.map { "- \($0)" }.joined(separator: "\n")
            // 获取处理过的标签名
            let label = category.label.trimmingCharacters(in: .whitespacesAndNewlines)
            
            promptIndex = promptIndex + index
            // 拼接当前分类的信息到提示词
            prompt += """
            
            ## \(promptIndex). “\(label)” 定义标准
            \(category.definition)
            ### 判断依据
            \(criteriaString.isEmpty ? "无具体判断标准。" : criteriaString)
            """
        }
        
        // 新增：处理附加判断要求
        let trimmedRequirements = additionPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRequirements.isEmpty {
            promptIndex += 1 // 增加索引号
            prompt += """
            
            ## \(promptIndex). 判断要求
            \(trimmedRequirements)
            """
        }
        
        // 提示词的固定结尾部分 (索引号需要根据是否添加了附加要求来调整)
        prompt += """
        
        ## \(promptIndex + 1). 最终输出要求
        输出必须是标准JSON数组格式，仅包含一个标签字符串，不得输出除数组外的任何字符。
        """
        
        return prompt // 返回最终生成的完整提示词
    }
}

@Model
class ImageClassifierLabel {
    var label: String       // 标签名称 (例如 "聊天记录")
    var definition: String  // 标签的定义描述
    var criteria: String    // 判断标准 (多行字符串，每行一个标准)
    var timesMap: Date = Date.now
    init(label: String, definition: String, criteria: String) {
        self.label = label
        self.definition = definition
        self.criteria = criteria
    }
}
