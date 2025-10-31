//
//  Services4LocalLLM.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/5/15.
//  Copyright © 2025 Tim. All rights reserved.
//

import MKServiceKit
import Foundation
import MKCoreTypes
import MKAPIClientKit
import MLXLMCommon

extension ServiceKit{
    public func getAIImageTitle(imgBase64: String, model: LMModel) async throws -> String{
        var params = LLMParams(model: model)
        //系统角色提示词,例如：作为一个图片分析专家，请根据图片的主题内容或者场景给这张图片起一个标题
        let prompt = "作为一个图片分析专家，请根据图片的主题内容或者场景给这张图片起一个标题，要求以纯文本形式返回，不带任何格式，最多不超过30个字符包含标点符号"
        
        params.messages.append(.init(role: .system, content: .text(prompt)))
        //用户角色的提示词
        params.messages.append(.init(role: .user, content: .image([.init(base64Str: imgBase64)])))
        
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)
        return res
    }
    
    public func getAIImageDescription(imgBase64: String, prompt: String, model: LMModel) async throws -> String{
        var params = LLMParams(model: model)
        //系统角色提示词,例如：作为一个图片分析专家，请根据图片的主题内容或者场景给这张图片起一个标题
        //params.messages.append(.init(role: .system, content: .text("作为一个房地产专家，帮我分析这套北京的房子的户型图，告诉我这个户型优缺点")))
        params.messages.append(.init(role: .system, content: .text(prompt)))
        //用户角色的提示词
        params.messages.append(.init(role: .user, content: .image([.init(base64Str: imgBase64)])))
        params.temperature = 0.0
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)
        return res
    }
    
    public func getAIImageKeywords(imgBase64: String, model: LMModel) async throws -> [String]{
        var params = LLMParams(model: model)
        //系统角色提示词
        params.messages.append(.init(role: .system, content: .text("请用最多5个关键字来代表这张图片,以数组的方式返回结果，例如:[\"中国\",\"生日\",\"北京\",\"吃饭\",\"和平饭店\"]")))
        params.messages.append(.init(role: .assistant, content: .text("以纯文本形式返回，不带任何格式")))
        //用户角色的提示词
        params.messages.append(.init(role: .user, content: .image([.init(base64Str: imgBase64)])))
        params.temperature = 0.0
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)

        guard let jsonData = res.data(using: .utf8) else{
            throw MOError("JSonData获取失败了，请检查返回数据")
        }
        let stringArray = try JSONDecoder().decode([String].self, from: jsonData)
        
        return stringArray
    }
    
    public func getAIImageClassifier(imgBase64: String, sysPrompt: String, model: LMModel) async throws -> [String]{
        var params = LLMParams(model: model)
        
        //系统角色提示词
        params.messages.append(.init(role: .system, content: .text(sysPrompt)))

        ///避免发散导致，意外的答案
        params.temperature = 0
        //用户角色的提示词
        params.messages.append(.init(role: .user, content: .image([.init(base64Str: imgBase64)])))
        
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)

        guard let jsonData = res.data(using: .utf8) else{
            throw MOError("JSonData获取失败了，请检查返回数据")
        }
        let stringArray = try JSONDecoder().decode([String].self, from: jsonData)
        
        return stringArray
    }
    
    
    func generateSenceClassifyPrompt(with categories: [(label: String, definition: String, criteria: [String])]) -> String {
        var prompt = """
        你是一个专注于图像分类的视觉大模型。用户将上传一张截图或照片，请你根据图像内容判断该图片属于下列哪一类，并按照要求返回结果。

        请严格遵守以下规则进行判断和输出：

        ## 1. 输出格式要求
        仅输出下列分类标签中的一个，格式为数组，例如：["标签名称"]
        不要包含任何解释、理由或额外文本，只返回数组结果。
        """

        for (index, category) in categories.enumerated() {
            prompt += """

            ## \(index + 2). “\(category.label)” 定义标准
            \(category.definition)

            ### 判断依据
            \(category.criteria.map { "- \($0)" }.joined(separator: "\n"))
            """
        }

        prompt += """

        ## 最终输出要求
        输出必须是标准JSON数组格式，仅包含一个标签字符串，不得输出除数组外的任何字符。
        """

        return prompt
    }
    ///通过视觉模型生成的描述 + OCR的结果，来还原一张图片的描述
    public func getAIImageDescrption(imageDes: String, ocrDes: String, combinedPrompt: String, model: LMModel, thinking: Bool) async throws -> (result: String, thinking: String?){
        var params = LLMParams(model: model)
        params.enable_thinking = thinking
        //系统角色提示词
        let noThink = thinking ? "" : "/no_think "
        params.messages.append(.init(role: .system, content: .text("\(noThink) \(combinedPrompt)")))
        params.messages.append(.init(role: .user, content: .text("图片标题：\(imageDes)\nOCR文字：\(ocrDes)")))
        params.temperature = 0.0
        ///开启思考模式，会导致Token数量变多
        params.max_tokens = thinking ? 1000 : 50
        params.enable_thinking = false
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)
        
        return extractThinking(from: res)
    }
    
    ///通过视觉模型生成的描述 + OCR的结果，来还原一张图片的描述
    func getAIImageKeywords(imageDes: String, ocrDes: String, combinedPrompt: String, model: LMModel, thinking: Bool) async throws -> ImageKeywords{
        var params = LLMParams(model: model)
        params.enable_thinking = thinking
        //系统角色提示词
        params.messages.append(.init(role: .system, content: .text("\(combinedPrompt)")))
        params.messages.append(.init(role: .user, content: .text("图片标题：\(imageDes)\nOCR文字：\(ocrDes)")))
        params.temperature = 0.0
        ///开启思考模式，会导致Token数量变多
        params.max_tokens = thinking ? 1000 : 50
        params.enable_thinking = thinking
        //params.response_format = .init(ImageKeywords())
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)
        
        let decoder = JSONDecoder()
        let keywords = try decoder.decode(ImageKeywords.self, from: res.data(using: .utf8)!)
        return keywords
    }
    
    ///通过大模型判断用户关注的关键字
    func getUserConcern(title: String, keywords: String, concerns: String, ocr: String, model: LMModel) async throws -> UConcernKeywords{
        var params = LLMParams(model: model)
        
        let combinedPrompt: String =
        """
        你是一名图片的关键词提取助手，图片标题：\(title)，图片中的关键词：\(keywords)，OCR内容："\(ocr)"
        请根据用户输入的关注信息，判断图片中是否可能含有用户正在关注的信息点：
        - 如果匹配，请以数组的形式返回图片中需要关注的信息的关键词
        返回json -keywords: [String]
        """
        
        params.enable_thinking = false
        params.messages.append(.init(role: .system, content: .text(combinedPrompt)))
        params.messages.append(.init(role: .user, content: .text(concerns)))
        params.temperature = 0.0
        ///开启思考模式，会导致Token数量变多
        params.max_tokens = 4000
        params.enable_thinking = false
        ///自定义用户的返回Json的格式
        //params.response_format = LLMResponseJSONFormat(UConcernKeywords())
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)
        
        
        if let data = res.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data, options: []) {
            if let array = json as? [Any], array.isEmpty {
                // 空数组，手动构造一个空的 UConcernKeywords
                let keywords = UConcernKeywords()
                // 继续处理
                return keywords
            } else {
                let decoder = JSONDecoder()
                // 正常解码
                let keywords = try decoder.decode(UConcernKeywords.self, from: data)
                // 继续处理
                return keywords
            }
        }else{
            throw MOError("用户关注的模型返回的数据，无法反序列化")
        }

        
    }
    
    func extractThinking(from text: String) -> (result: String, thinking: String?) {
        //let pattern = "<think>.*?</think>\\s*"
        let pattern = "<think>([\\s\\S]*?)</think>\\s*"
        do {
            let regex = try NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
            let range = NSRange(text.startIndex..., in: text)
            
            // 提取第一个think的内容
            var thinkContent: String? = nil
            if let match = regex.firstMatch(in: text, options: [], range: range),
               match.numberOfRanges > 1,
               let thinkRange = Range(match.range(at: 1), in: text) {
                thinkContent = String(text[thinkRange])
            }
            
            // 移除think标签及内容
            let cleanedText = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
            
            return (cleanedText.removePrefixAndSuffixNewline(),
                    thinkContent?.removePrefixAndSuffixNewline())
        } catch {
            MOLog("正则表达式错误: \(error)")
            return (text, nil)
        }
    }
    
    ///通过标题和OCR判断是否需要进行提醒
    func predicateRemainder(title: String, ocr: String, model: LMModel) async throws -> URemainder{
        var params = LLMParams(model: model)
        ///文字中是否存在未来的时间
        guard let fdate = extractExplicitFutureDates(from: ocr, referenceDate: .now).first else{
            MOLog("不存在未来的时间，无需预测")
            return URemainder()
        }
        
        let combinedPrompt: String =
        """
        你是一名图片分析专家，图片标题：\(title)，OCR内容："\(ocr)"
        请根据图片的标题以及OCR的内容，以及用户输入的时间综合判断用户是否有在这个时间点设置提醒的意图：
        - 如果有，返回设置提醒的时间(rdate)以及需要提醒的事件标题(title)
        - 返回的时间格式统一转成"yyyy-MM-dd'T'HH:mm"的格式返回
        - 必须按照给定的Json格式返回
        """
        
        params.enable_thinking = false
        params.messages.append(.init(role: .system, content: .text(combinedPrompt)))
        params.messages.append(.init(role: .user, content: .text(fdate.description(with: .current))))
        params.temperature = 0.0
        ///开启思考模式，会导致Token数量变多
        params.max_tokens = 4000
        ///自定义用户的返回Json的格式
        //params.response_format = LLMResponseJSONFormat(URemainder())
        let res = try await APIClientKit.shared.LocalLLMPostCompletion(params: params)
        
        let decoder = JSONDecoder()
        decoder.setDateFormat(format: "yyyy-MM-dd'T'HH:mm")
        let remainder = try decoder.decode(URemainder.self, from: res.data(using: .utf8)!)

        return remainder
    }
}
extension String {
    func removePrefixAndSuffixNewline() -> String {
        var newStr = self
        if self.hasPrefix("\n") {
            newStr = String(newStr.dropFirst())
        }
        
        if self.hasSuffix("\n") {
            newStr = String(newStr.dropLast())
        }
        
        return newStr
    }
}
