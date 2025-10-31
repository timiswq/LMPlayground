//
//  ImageView.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/3/18.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI
import MKServiceKit
import MKCoreTypes
import UniformTypeIdentifiers
import SwiftData
import CoreLocation

struct ImageView: View {
    @AppStorage("ConcerWords") var defualtConcerns = "特斯拉、小米、荔枝、房价、跑车、空调、董超、演唱会"
    @Environment(\.modelContext) private var modelContext
    @Environment(LBSManager.self) private var lbsHelper
    @Binding var localModels: [LMModel]
    @Binding var selectedItem: String?  // 追踪当前选中的项
    
    var imageItem: ImageItem?
    
    private let imageHeight: CGFloat = 500
    @State private var showFileImporter = false
    //var handlePickedImage: (URL) -> Void
    @State private var nsImage : NSImage? //= NSImage(systemSymbolName: "heart",accessibilityDescription: nil)
    @State private var base64Str: String?
    
    @State private var keywords : [String] = []//["中国","日本"]
    @State private var description : String = ""//中国人名晚睡" //""

    @State private var vlmModel: LMModel = .qwen2_5_VL_7b
    @State private var llmModel: LMModel = .qwen3_8b
    
    @State private var systemPrompt: String = "作为一个图片分析专家，请根据图片的主题内容或者场景给这张图片起一个标题，并且以纯文本形式返回，不带任何格式"
    
    @State private var aiRequestState: TransactionState = .noImage
    @State private var title: String = "AI图片处理器"
    ///处理时间，单位秒
    @State private var processTime: Int = 0
    ///OCR的拼接结果
    @State private var ocrDesc: String = ""
    ///融合OCR和视觉模型的总结的提示词
    ///@State private var combinedScenePrompt: String = "你是一个场景简述助手。根据图片标题与OCR文字，用户最有可能用来搜索这张图片的5个关键词，只返回关键词，例如[xxxx、xxx、xx]。"
    @State private var combinedScenePrompt: String = "你是一个场景简述助手。根据图片标题与OCR文字，用户最有可能用来搜索这张图片的5个关键词，只返回关键词，以指定的Json格式返回"
    @State private var enableThinking = false
    //深度思考后的描述
    @State private var deepDes: String = ""
    //如果有深度思考的话，展示深度思考的内容
    @State private var deepThinking: String?
    @State private var deepThkIsExpand: Bool = false
    ///位置名称
    @State private var address: String?
    ///关注点的描述
    ///@State private var userConcernDes: String = defualtConcerns
    ///处理时间，单位秒
    @State private var concernProcessTime: Int = 0
    @State private var remainderProcessTime: Int = 0

    @State private var recommands: [RecommandOperation] = []
    @State private var refreshFlag = false
    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(columns: [.init(alignment: .leading), .init()]) {
                ///文字功能区
                formArea
                ///图片展示区
                imageArea
                ///Grid空间占位
                Spacer()
                
                HStack {
                    ForEach(keywords, id: \.self) { word in
                        Text(word)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            
            Form {
                TextEditor(text: $defualtConcerns)
                    .scrollContentBackground(.hidden)
                    .multilineTextAlignment(.leading)
                    .padding(10)
                    .kerning(1.2)
                    .frame(maxWidth: .infinity)
                    .background(.white, in: .rect(cornerRadius: 5))
                ForEach(recommands){ rec in
                    RecommandBtn(recommand: rec)
                }
            }
        }
        .navigationTitle(title)
        .padding()
        .frame(minWidth: 640, minHeight: 480)
        .onChange(of: selectedItem, initial: true) { oldValue, newValue in
            initailUI()
        }
    }
    
    @ViewBuilder
    var imageArea: some View{
        VStack(spacing: 0) {
            Color.clear
                .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                .frame(maxHeight: .infinity)
                //.frame(height: imageHeight)
                .clipped()
                .overlay {
                    if let nsImage{
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: .infinity)
                            .accentColor(refreshFlag ? .clear : nil)
                            .onTapGesture(count: 2) {
                                MOLog("页面刷新了")
                                refreshFlag.toggle()
                            }
                    }else{
                        Button {
                            showFileImporter = true
                        } label: {
                            VStack {
                                Image(systemName: "plus.square.dashed")
                                    .resizable()
                                    .frame(width: 150, height: 150)
                                Text("拖拽图片到此")
                                    .font(.callout)
                            }
                            .foregroundStyle(.gray.gradient)
                        }
                        .buttonStyle(.borderless)
                        .padding()
                    }
                }
                .overlay(alignment: .bottomTrailing, content: {
                    PasteButton(supportedContentTypes: [.tiff, .png]) { providers in
                        if let provider = providers.first {
                            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                                if let data = data {
                                    MOLog("有新的图片进来咯")
                                    Task {
                                        let fileName = "\(data.md5String()).png"
                                        let url = FileManager.default.temporaryDirectory.appending(component: fileName)
                                        try data.write(to: url)
                                        
                                        try await saveImageWithURL(url: url)
                                    }
                                }
                            }
                        }
                    }
                })
                .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.png, .jpeg]) { result in
                    switch result {
                    case .success(let file):
                        Task {
                            try await saveImageWithFileSelection(file: file)
                        }
                    case .failure(let error):
                        MOError("读取文档失败:\(error)")
                        // handle error
                        aiRequestState = .failed
                    }
                }
                .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                    handleDrop(providers: providers)
                }
            
            VStack {
                if let address = imageItem?.address{
                    Text(address)
                }
                Text("长：\(imageItem?.height ?? 0)，宽：\(imageItem?.width ?? 0)")
            }
            .font(.caption)
            .fontDesign(.rounded)
        }
        
    }
    
    
    @ViewBuilder
    var formArea: some View{
        VStack {
            Form {
                LabeledContent("视觉模型") {
                    Picker("", selection: $vlmModel) {
                        ForEach(localModels, id:\.self){ model in
                            if model.isVisionModel{
                                Text(model.displayName)
                            }
                        }
                    }
                    .pickerStyle(.inline)
                }
                
                LabeledContent("视觉模型提示词") {
                    TextEditor(text: $systemPrompt)
                        .scrollContentBackground(.hidden)
                        .multilineTextAlignment(.leading)
                        .padding(10)
                        .kerning(1.2)
                        .frame(maxWidth: .infinity)
                        .background(.white, in: .rect(cornerRadius: 5))
                        .overlay(alignment: .bottomTrailing) {
                            PasteButton(payloadType: String.self) { strs in
                                systemPrompt = strs.first ?? ""
                            }
                        }
                        .frame(height: 100)
                }
                
                LabeledContent("视觉模型描述") {
                    Text(description)
                        .multilineTextAlignment(.leading)
                        .kerning(1.2)
                        .padding(10)
                        .frame(maxWidth: .infinity)
                        .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                        .textSelection(.enabled)
                }
                
                LabeledContent("本地OCRs") {
                    TextEditor(text: $ocrDesc)
                        .scrollContentBackground(.hidden)
                        .multilineTextAlignment(.leading)
                        .padding(10)
                        .kerning(1.2)
                        .frame(maxWidth: .infinity)
                        .background(.white, in: .rect(cornerRadius: 5))
                        .overlay(alignment: .bottomTrailing) {
                            PasteButton(payloadType: String.self) { strs in
                                ocrDesc = strs.first ?? ""
                            }
                        }
                        .frame(height: 100)
                }
                
                LabeledContent("文字模型") {
                    Picker("", selection: $llmModel) {
                        ForEach(localModels, id:\.self){ model in
                            if model.isLanguageModel{
                                Text(model.displayName)
                            }
                        }
                    }
                    .pickerStyle(.inline)
                }
                
                LabeledContent("附加") {
                    Toggle("推理", isOn: $enableThinking)
                }
                
                LabeledContent("融合提示词") {
                    TextEditor(text: $combinedScenePrompt)
                        .scrollContentBackground(.hidden)
                        .multilineTextAlignment(.leading)
                        .padding(10)
                        .kerning(1.2)
                        .frame(maxWidth: .infinity)
                        .background(.white, in: .rect(cornerRadius: 5))
                        .overlay(alignment: .bottomTrailing) {
                            PasteButton(payloadType: String.self) { strs in
                                combinedScenePrompt = strs.first ?? ""
                            }
                        }
                        .frame(height: 100)
                }
                
                LabeledContent("融合结果") {
                    VStack(spacing: 5) {
                        if enableThinking{
                            HStack(alignment: .top, spacing: 5) {
                                Text(deepThinking ?? "没有推理")
                                    .lineLimit(deepThkIsExpand ? nil : 1)
                                    .font(.callout)
                                    .padding(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity)
                                    .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                                    .textSelection(.enabled)

                                Button("", systemImage: deepThkIsExpand ? "chevron.up" : "chevron.down") {
                                    withAnimation {
                                        deepThkIsExpand.toggle()
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        
                        HStack(alignment: .top) {
                            Text(deepDes)
                                .multilineTextAlignment(.leading)
                                .kerning(1.2)
                                .padding(10)
                                .frame(maxWidth: .infinity)
                                .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                                .textSelection(.enabled)
                            Text("\(processTime) 秒")
                                .multilineTextAlignment(.leading)
                                .kerning(1.2)
                                .padding(10)
                                .frame(width: 60)
                                .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            
            Spacer()
            let config = AnimatedButton.Config(
                title: aiRequestState.rawValue,
                foregroundColor: .white,
                background: aiRequestState.color,
                symbolImage: aiRequestState.image
            )
            
            AnimatedButton(config: config, onTap: AnalysImage)
                .disabled(aiRequestState == .idle ? false : true)
        }
    }
    
    func AnalysImage() {
        Task {
            self.recommands = []
            guard let base64Str else{
                aiRequestState = .noImage
                throw MOError("图片为空")
            }
            do{
                try await AIImageScan(base64: base64Str)
                MOLog("图片分析完毕！！！")
                aiRequestState = .completed
                try await Task.sleep(for: .seconds(1))
                aiRequestState = .idle
            }catch {
                MOError("分析出错：\(error.localizedDescription)")
                aiRequestState = .failed
                try await Task.sleep(for: .seconds(1))
                aiRequestState = .idle
            }
        }
    }
    
    func AIImageScan(base64: String) async throws {
        guard let imageItem else{
            throw MOError("图片对象为空无法执行")
        }
//        guard let llmModel else{
//            throw MOError("必须选择一个语言模型以及视觉模型，否则无法启用AI的功能")
//        }
        let start = Date.now
        aiRequestState = .vlmProcessing
        self.description = try await ServiceKit.shared.getAIImageDescription(imgBase64: base64, prompt: systemPrompt, model: vlmModel)
        aiRequestState = .ocring
        let ocrTxts = try await ServiceKit.shared.getImageOCRResutls(imageData: imageItem.data)
        self.ocrDesc = ocrTxts.joined(separator: " ")

//        self.keywords = try await ServiceKit.shared.getAIImageKeywords(imgBase64: base64, model: llmModel)
        if !combinedScenePrompt.isEmpty{
            aiRequestState = .llmProcessing
            let keywords = try await ServiceKit.shared.getAIImageKeywords(imageDes: description, ocrDes: ocrDesc, combinedPrompt: combinedScenePrompt, model: llmModel, thinking: enableThinking)
            self.deepDes = keywords.keywords.joined(separator: ",")
//            if let think = res.thinking{
//                self.deepThinking = think
//            }

        }
        
        let end = Date.now
        self.processTime = start.difference(accurate: .second, compareDate: end) ?? -1
        
        
        ///对于用户的关注点进行判断
        aiRequestState = .llmProcessing
        MOLog("用户关注分析")
        let concernRes = try await ServiceKit.shared.getUserConcern(title: title, keywords: deepDes, concerns: defualtConcerns, ocr: ocrDesc, model: .qwen3_14b_a)
        
        let concernEnd = Date.now
        let concernCost = end.difference(accurate: .second, compareDate: .now) ?? -1
        if concernRes.keywords.count > 0 {
            recommands.append(.searching(keywords: concernRes.keywords, cost: concernCost))
        }
        
        ///是否进行提醒的判断
        aiRequestState = .llmProcessing
        MOLog("用户日程分析")
        let remainder = try await ServiceKit.shared.predicateRemainder(title: title, ocr: ocrDesc, model: .qwen3_14b_a)
        
        let remainderCost = concernEnd.difference(accurate: .second, compareDate: .now) ?? -1
        if !remainder.title.isEmpty {
            self.recommands.append(.addRemainder(title: remainder.title, time: remainder.rdate, cost: remainderCost))
        }
    }
    
    func initailUI(){
        self.keywords = []
        self.description = ""
        self.deepDes = ""
        self.ocrDesc = ""
        self.processTime = 0
        //self.aiConcerns = .init()
        //self.userConcernDes = defualtConcerns
        self.concernProcessTime = 0
        self.recommands = []
        if let imageItem {
            self.nsImage = NSImage(data: imageItem.data)
            self.base64Str = imageItem.base64Str
            self.aiRequestState = .idle
            self.title = imageItem.title
        }else{
            self.nsImage = nil
            self.base64Str = nil
            self.aiRequestState = .noImage
            self.title = "将图片拖拽到APP"
        }
    }
    
    func saveImageWithFileSelection(file: URL) async throws {
        let gotAccess  = file.startAccessingSecurityScopedResource()
        guard gotAccess else{
            aiRequestState = .failed
            throw MOError("用户不允许获取当前的文件信息")
        }
        try await saveImageWithURL(url: file)
        file.stopAccessingSecurityScopedResource()
    }
    
    func saveImageWithURL(url: URL)  async throws {
        let imageData = try Data(contentsOf: url)

        guard let image = NSImage(data: imageData) else{
            aiRequestState = .failed
            throw MOError("获取NSImage数据出错了")
        }
        let base64 = try ServiceKit.shared.generateBase64Str(imageUrl: url)
        
        initailUI()
        self.nsImage = image
        self.base64Str = base64
        aiRequestState = .loading
        ///设置图片的标题，根据标题
        let title: String = url.pathComponents.last ?? "未知文件"

        let file = try ServiceKit.shared.getFileInfo(url: url)
        let imageInfo = try ServiceKit.shared.getImageInfo(imageData: imageData)
        
        let newItem = ImageItem(title: title, data: imageData, base64: base64)
        MOLog("文件名：\(file.name), 创建时间:\(file.created.ISO8601Format())")
        MOLog("长：\(imageInfo.height), 宽：\(imageInfo.width)")
        newItem.height = imageInfo.height
        newItem.width = imageInfo.width
        
        let address :String
        
        if let location = imageInfo.location{
            MOLog("拍摄地址：\(location)")
            address = await lbsHelper.reverseGeocode(coordinate: location)
        }else{
            let lbs = await lbsHelper.awaitCurrentLocation()
            newItem.location = lbs
            MOLog("获取到用户当前位置\(lbs)")
            address = await lbsHelper.reverseGeocode(coordinate: lbs)
            MOLog("地址：\(address)")
        }
        newItem.address = address
        
        if let created = imageInfo.created{
            MOLog("使用拍摄时间：\(created.ISO8601Format()) 替换 创建时时间")
            newItem.created = created
        }else{
            newItem.created = file.created
        }
        
        modelContext.insert(newItem)
        try modelContext.save()
        
        MOLog("新的元素ID：\(newItem.persistentModelID)")
        MOLog("新元素的MD5: \(newItem.dataMD5)")
        
        withAnimation {
            self.selectedItem = newItem.dataMD5
        }

        
        aiRequestState = .completed
        try await Task.sleep(for: .seconds(1))
        aiRequestState = .idle
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier("public.file-url") {
                provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { (item, error) in
                    DispatchQueue.main.async {
                        if let urlData = item as? Data,
                            let url = URL(dataRepresentation: urlData, relativeTo: nil) {
                            Task {
                                try await saveImageWithURL(url: url)
                            }
                        }
                    }
                }
                return true
            }
        }
        return false
    }
}

#Preview {
    ContentView(selectedItem: nil)
}
