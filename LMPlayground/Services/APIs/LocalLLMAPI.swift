//
//  Untitled.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/3/18.
//  Copyright © 2025 Tim. All rights reserved.
//

import MKAPIClientKit
import MKCoreTypes
import Foundation
///本地大模型开放的接口，必须符合OpenAI的模型接口规范
///GET /v1/models   模型列表
///POST /v1/chat/completions  聊天式交互
///POST /v1/completions          ZeroShot模式
///POST /v1/embeddings          向量标准化
extension APIClientKit{
    //static let localLLMUrl = "http://localhost:1234/v1/chat/completions"
    static let localLLMUrl = "https://esp.xkw.cn/ai/v1/chat/completions"
    //static let localModelsURL = "http://localhost:1234/v1/models"
    static let localModelsURL = "https://esp.xkw.cn/ai/v1/models"
    static let remote_LLMApiKey = "sk-e1e67343ec23417eb7a421c0a84796b2"
    ///本地大语言模型的completionChat，一次性对话模式
    public func LocalLLMPostCompletion(params: LLMParams) async throws -> String{
        let headers = ["Authorization":"Bearer \(APIClientKit.remote_LLMApiKey)"]
        let data = try await serverRequest(type: .POST,
                                           urlString: APIClientKit.localLLMUrl,
                                           sParams: params,
                                           headers: headers,
                                           timeout: 300)
        let decoder = JSONDecoder()
        decoder.setDateFormat(format: MarkOnceConfig.remoteDateFormat)
        let results = try decoder.decode(LMCCompletionResponse.self, from: data)

        guard let res = results.choices.first?.message.content else{
            throw MOError("返回的结果为空")
        }
        return res
    }
    
    public func getLocalModels() async  throws -> [LMModel]{
        let headers = ["Authorization":"Bearer \(APIClientKit.remote_LLMApiKey)"]
        let data = try await serverRequest(type: .GET,
                                           urlString: APIClientKit.localModelsURL,
                                           headers: headers)
        let decoder = JSONDecoder()
        decoder.setDateFormat(format: MarkOnceConfig.remoteDateFormat)
        //let results = try decoder.decode(LocalModelsResponse.self, from: data)
        let results = try decoder.decode(LocalModelsResponse.self, from: data)
        var localModels: [LMModel] = []
        
        results.data.forEach { model in
            if let llm = LMModel(id: model.id){
                MOLog("发现当前可以用模型：\(llm.displayName)")
                localModels.append(llm)
            }else{
                MOLog("暂时不支持的模型：\(model.id)")
            }
        }
        return localModels
    }
}

///当前APP支持的模型样本
extension LMModel{
    public static let qwen2_5_VL_7b = LMModel(id: "qwen2.5-vl-7b-instruct")!
    public static let Internvl3_14b = LMModel(id: "internvl3-14b-instruct")!
    public static let qwen3_8b = LMModel(id: "qwen3-8b")!
    public static let qwen3_32b = LMModel(id: "qwen3-32b-mlx")!
    public static let qwen3_0_6b = LMModel(id: "qwen3-0.6b")!
    public static let qwen2_5_VL_32b = LMModel(id: "qwen2.5-vl-32b-instruct")!
    public static let qwen3_14b = LMModel(id: "qwen3-14b-mlx")!
    public static let qwen3_14b_a = LMModel(id: "qwen3-14b")!
}
