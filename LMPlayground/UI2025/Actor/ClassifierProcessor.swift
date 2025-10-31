//
//  ClassifierProcessor.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/4/14.
//  Copyright © 2025 Tim. All rights reserved.
//

import Foundation
import MKCoreTypes
import SwiftUI // 需要 SwiftUI 来处理 Image (如果需要预览) 或 Color (用于日志) 等，但主要是 Foundation
import MKServiceKit

// 定义可能的错误类型
enum ProcessingError: Error, LocalizedError {
    case invalidURL(String)
    case folderReadError(Error)
    case fileReadError(URL, Error)
    case base64EncodingError(URL)
    case apiRequestEncodingError(Error)
    case networkError(URL, Error)
    case apiResponseDecodingError(URL, Error)
    case apiErrorResponse(String) // API 返回的错误信息
    case tagParsingError(String)
    case jsonWriteError(Error)
    case unsupportedImageFormat(String) // 例如非 JPEG/PNG
    case insufficientAnnotationClasses // 类别数量不足
    case datasetIncomplete(missingInfo: String) // 数据集缺少类别

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url): return "无效的 API 地址: \(url)"
        case .folderReadError(let err): return "读取文件夹内容失败: \(err.localizedDescription)"
        case .fileReadError(let url, let err): return "读取文件失败 \(url.lastPathComponent): \(err.localizedDescription)"
        case .base64EncodingError(let url): return "Base64 编码失败: \(url.lastPathComponent)"
        case .apiRequestEncodingError(let err): return "构造 API 请求失败: \(err.localizedDescription)"
        case .networkError(let url, let err): return "网络请求失败 \(url.absoluteString): \(err.localizedDescription)"
        case .apiResponseDecodingError(let url, let err): return "解析 API 响应失败 \(url.absoluteString): \(err.localizedDescription)"
        case .apiErrorResponse(let msg): return "API 返回错误: \(msg)"
        case .tagParsingError(let text): return "解析标签失败: \(text)"
        case .jsonWriteError(let err): return "写入 annotations.json 失败: \(err.localizedDescription)"
        case .unsupportedImageFormat(let ext): return "不支持的图片格式: \(ext)"
        case .insufficientAnnotationClasses: return "错误：图像标注类别必须多于两个才能进行数据集划分。"
        case .datasetIncomplete(let missingInfo): return "错误：数据集类别不完整。\(missingInfo)"
        }
    }
}

// 用于传递处理进度的结构体
struct ProcessingProgress {
    let processedFiles: Int
    let totalFiles: Int
    let currentFileName: String? // 当前正在处理的文件名
}

// 用于最终输出 annotations.json 和 SwiftUI 列表显示
struct ImageAnnotation: Codable, Identifiable {
    var id = UUID()
    var image: String // 文件名
    var annotations: [String]
    var imageUrl: URL
    // Codable 会自动处理 String 和 [String]
    // Identifiable 需要 id
}
// Structure for encoding to JSON
struct AnnotationJSONEntry: Codable {
    let image: String // Filename only, e.g., "IMG_1234.PNG"
    let annotations: [String]
}

///数据集，打标后的统计结果
struct ImageLabeledCounter{
    ///数据集名称
    var name : String
    ///数据集
    var total: Int = 0
    ///标签
    var labels : [String: Int] = [:]
}

struct ClassifierProcessor{
    // 定义允许的图片扩展名
    private let allowedImageExtensions = ["jpg", "jpeg", "png"]
    
    func processImages(folderURL: URL,
                       resultInJson: Bool,
                       prompt: String,
                       tags: [String],
                       processing: @MainActor (Int)->(),
                       dataCompletion: @MainActor([ImageLabeledCounter])->()) async throws {
        // 1. 验证类别数量，必须超过两类
        guard tags.count >= 2 else {
            throw ProcessingError.insufficientAnnotationClasses
        }
        let allAnnotationClassesSet = Set(tags)
        
        var imageFiles: [URL] = []
        var successfullyProcessedAnnotations: [ImageAnnotation] = []
        
        let allFiles = try FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil)
        imageFiles = allFiles.filter({ url in
            allowedImageExtensions.contains(url.pathExtension.lowercased())
        })
        
        MOLog(.now, "目录中的图片数量：\(imageFiles.count)")
        guard let qwen32b = LMModel(id: "qwen2.5-vl-32b-instruct") else{
            throw MOError("千问32B模型暂不支持")
        }
        for (index, imageURL) in imageFiles.enumerated(){
            do {
                // 读取图片数据 (注释掉的代码保持不变)
                // ...
                // 生成图片的Base64的编码
                let base64 = try ServiceKit.shared.generateBase64Str(imageUrl: imageURL)
                processing(index)
                
                var keywords = try await ServiceKit.shared.getAIImageClassifier(imgBase64: base64, sysPrompt: prompt, model: qwen32b)
                MOLog("第\(index)个，标签：\(keywords)")
                //修正标签中不存在的数据，不存在则改成"other"
                if !tags.contains(where: {$0 == keywords.first}){
                    keywords.insert(tags.last!, at: 0)
                    MOLog("意外标签修正，修正后标签：\(keywords)")
                }
                // 添加到结果列表
                let annotation = ImageAnnotation(image: imageURL.lastPathComponent, annotations: keywords, imageUrl: imageURL)
                successfullyProcessedAnnotations.append(annotation)
                
            } catch let imageError {
                MOError("识别 \(imageURL.path()) 出错: \(imageError.localizedDescription)")
                // 考虑是否需要更详细的错误处理或记录
                continue // 继续处理下一张图片
            }
        }
        
        // 3. 按类别动态分组
        var groupedAnnotations: [String: [ImageAnnotation]] = [:]
        tags.forEach { groupedAnnotations[$0] = [] } // 初始化字典
        
        for item in successfullyProcessedAnnotations {
            guard let mainAnnotationString = item.annotations.first else {
                MOLog("警告：图片 \(item.imageUrl.lastPathComponent) 没有标注")
                continue
            }
            
            groupedAnnotations[mainAnnotationString]?.append(item)
        }
        
        // 打印类别分布
        MOLog("类别分布:")
        var totalCount = 0
        for (category, items) in groupedAnnotations {
            MOLog("  - \(category): \(items.count)")
            totalCount += items.count
        }
        MOLog("总计: \(totalCount)")
        
        // 4. 按比例分配到数据集
        MOLog("开始分配数据集...")
        
        // 打乱每个类别的顺序
        for category in groupedAnnotations.keys {
            groupedAnnotations[category]?.shuffle()
        }
        
        // 定义数据集比例
        let trainRatio = 0.8
        let validationRatio = 0.1
        // let testRatio = 0.1 // 剩余部分自动为 test
        
        // 定义函数来切分列表
        func splitList(_ list: [ImageAnnotation]) -> (train: [ImageAnnotation], validation: [ImageAnnotation], test: [ImageAnnotation]) {
            let count = list.count
            let trainCount = Int(Double(count) * trainRatio)
            let validationCount = Int(Double(count) * validationRatio)
            // 测试集数量为剩余部分
            let testCount = count - trainCount - validationCount
            
            let trainData = Array(list.prefix(trainCount))
            let validationData = Array(list.dropFirst(trainCount).prefix(validationCount))
            let testData = Array(list.suffix(testCount)) // 使用 suffix 获取最后 testCount 个元素
            
            // 确保即使数量很少也能正确分配 (特别是 testCount 可能为负数或0的情况)
            // 上面的逻辑已经能处理 count < 1 / ratio 的情况，suffix(0) 返回空数组
            
            return (trainData, validationData, testData)
        }
        
        // 动态切分和合并
        var trainingData: [ImageAnnotation] = []
        var validationData: [ImageAnnotation] = []
        var testingData: [ImageAnnotation] = []
        
        for (_, list) in groupedAnnotations {
            let (train, validation, test) = splitList(list)
            trainingData.append(contentsOf: train)
            validationData.append(contentsOf: validation)
            testingData.append(contentsOf: test)
        }
        
        // 打乱最终的数据集，确保类别混合
        trainingData.shuffle()
        validationData.shuffle()
        testingData.shuffle()
        
        MOLog("数据集初步分配完成: Training(\(trainingData.count)), Validation(\(validationData.count)), Testing(\(testingData.count))")
        
        // 5. 验证每个数据集是否包含所有类别
        func checkDatasetCompleteness(data: [ImageAnnotation], setName: String, allClasses: Set<String>) -> (Bool, Set<String>) {
            let presentClasses = Set(data.compactMap { item -> String? in
                guard let mainAnnotation = item.annotations.first else { return nil }
                return mainAnnotation
            })
            let missingClasses = allClasses.subtracting(presentClasses)
            return (missingClasses.isEmpty, missingClasses)
        }
        
        let (isTrainingComplete, missingTrain) = checkDatasetCompleteness(data: trainingData, setName: "Training", allClasses: allAnnotationClassesSet)
        let (isValidationComplete, missingVal) = checkDatasetCompleteness(data: validationData, setName: "Validation", allClasses: allAnnotationClassesSet)
        let (isTestingComplete, missingTest) = checkDatasetCompleteness(data: testingData, setName: "Testing", allClasses: allAnnotationClassesSet)
        
        guard isTrainingComplete, isValidationComplete, isTestingComplete else {
            var missingInfo = ""
            if !isTrainingComplete { missingInfo += "Training 缺少: \(missingTrain.map { $0 }.joined(separator: ", ")); " }
            if !isValidationComplete { missingInfo += "Validation 缺少: \(missingVal.map { $0 }.joined(separator: ", ")); " }
            if !isTestingComplete { missingInfo += "Testing 缺少: \(missingTest.map { $0 }.joined(separator: ", ")); " }
            MOLog("错误：数据集类别不完整。\(missingInfo)将不会创建数据集目录。")
            throw ProcessingError.datasetIncomplete(missingInfo: missingInfo.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        
        MOLog("数据集类别完整性验证通过。")
        
        // 6. 文件操作与 JSON 生成 (仅在验证通过后执行)
        MOLog("开始创建数据集目录和文件...")
        let datasets = [
            ("Training", trainingData),
            ("Validation", validationData),
            ("Testing", testingData)
        ]
        //同来统计最后各个数据集的结果
        var resultCounters : [ImageLabeledCounter] = []
        let jsonEncoder = JSONEncoder()
        jsonEncoder.outputFormatting = .prettyPrinted // 使 JSON 文件更易读
        var allJsonEntries: [AnnotationJSONEntry] = []
        for (setName, dataList) in datasets {
            var counter = ImageLabeledCounter(name: setName)
            MOLog("正在处理 \(setName) 数据集...")
            let setDirectoryURL = folderURL.appendingPathComponent(setName, isDirectory: true)
            //在训练数据集的目录下面建立标签目录
            var tagDirectoryURLs : [String: URL] = [:]
            tags.forEach{
                let tagDirectory = setDirectoryURL.appending(path: $0, directoryHint: .isDirectory)
                tagDirectoryURLs[$0] = tagDirectory
            }
            // 创建目录
            do {
                try FileManager.default.createDirectory(at: setDirectoryURL, withIntermediateDirectories: true, attributes: nil)
                MOLog("  已创建或确认目录: \(setDirectoryURL.path)")
                if !resultInJson{
                    ///如果结果是Json文集记录的话则不用创建标签文件夹
                    for (tagName, tagURL) in tagDirectoryURLs{
                        try FileManager.default.createDirectory(at: tagURL, withIntermediateDirectories: true, attributes: nil)
                        MOLog("  已创建Tag目录: \(tagName)")
                    }
                }
            } catch {
                // 如果目录创建失败，这是一个严重问题，可能需要停止整个过程或记录更严重的错误
                throw MOError("严重错误：无法创建目录 \(setDirectoryURL.path): \(error)。将跳过此数据集。")
            }
            
            var jsonEntries: [AnnotationJSONEntry] = []
            
            // 复制文件并准备 JSON
            for item in dataList {
                let sourceUrl = item.imageUrl
                let fileName = sourceUrl.lastPathComponent
                let destinationUrl = setDirectoryURL.appendingPathComponent(fileName)
                ///如果需要按照标签目录分类的话，这里补充一下标签的目录
                do {
                    if resultInJson{
                        ///结果是以Json文件方式呈现
                        try FileManager.default.copyItem(at: sourceUrl, to: destinationUrl)
                        // 创建 JSON 条目
                        let jsonEntry = AnnotationJSONEntry(image: fileName, annotations: item.annotations)
                        jsonEntries.append(jsonEntry)
                    }else{
                        //结果是将图片放到不同的标签文件夹中
                        if let tagDir = tagDirectoryURLs[item.annotations.first!]{
                            let tagFile = tagDir.appending(path: fileName)
                            try FileManager.default.copyItem(at: sourceUrl, to: tagFile)
                        }
                    }
                    ///统计数据调整
                    if let labelName = item.annotations.first{
                        counter.labels[labelName] = (counter.labels[labelName] ?? 0) + 1
                        counter.total += 1
                    }
                } catch {
                    MOError("  错误：无法复制文件 \(fileName) 到 \(setName) 目录: \(error)")
                    // 注意：如果复制失败，此图片将不会包含在 JSON 中
                    continue
                }
            }
            
            // 生成 JSON 文件
            if !jsonEntries.isEmpty {
                let jsonFileURL = setDirectoryURL.appendingPathComponent("annotations.json")
                do {
                    let jsonData = try jsonEncoder.encode(jsonEntries)
                    try jsonData.write(to: jsonFileURL, options: .atomic)
                    MOLog("  已生成 \(setName)/annotations.json 文件。")
                } catch let jsonError {
                    MOError("  错误：无法生成或写入 \(setName)/annotations.json: \(jsonError)")
                    // 抛出原始的 JSON 写入错误，以便上层调用者知道
                    throw ProcessingError.jsonWriteError(jsonError)
                }
                ///将数据汇总
                allJsonEntries.append(contentsOf: jsonEntries)
            } else {
                MOLog("  注意：\(setName) 数据集为空或所有文件复制失败，未生成 annotations.json。")
            }
            
            ///统计结果汇总
            resultCounters.append(counter)
            MOLog("数据集\(counter.name)统计完毕，总计元素：\(counter.total), 标签数：\(counter.labels.keys.count)")
        }
        
        if !allJsonEntries.isEmpty {

            let outputURL = folderURL.appendingPathComponent("annotations.json")
            let jsonData = try jsonEncoder.encode(allJsonEntries)
            
            // 如果文件存在，则先删除
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }
            // 写入数据，使用 .atomic 选项确保写入的原子性
            try jsonData.write(to: outputURL, options: .atomic)
            
            MOLog("数据集生成成功完成,本地文件夹创建成功。")
        } else {
            MOLog("allJsonEntries为空，未生成 annotations.json。")
        }
                
        dataCompletion(resultCounters)
    }
}
