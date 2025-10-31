//
//  TrainingSetProcessorView.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/4/15.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI
import MKCoreTypes
import MKServiceKit
import MKCommonUI
import Foundation
import UniformTypeIdentifiers

struct TrainingSetProcessorView: View {
    @Environment(\.modelContext) private var modelContext

    // MARK: - States
    @State private var directoryURL: URL?
    @State private var selectedDirectoryImageCount: Int = 0

    @State private var newTagText: String = ""

    @State private var results: [ImageLabeledCounter]?

    @State private var errorMessage: String?
    @State private var isProcessing: Bool = false
    @State private var showFileImporter: Bool = false
    
    @State private var processingText: String = "正在处理，请稍候..."

    @Bindable var imageSet: ImageSet
    
    @Binding var selectedItem: String?
    @State private var resultsIn: DataSetResultType = .folder
    // MARK: - Body
    var body: some View {
        ZStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 16) {
                // 1) 选择目录
                GroupBox(label: Label("选择图片目录", systemImage: "folder")) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(directoryURL?.path() ?? "未选择")
                                .foregroundColor(directoryURL == nil ? .red : .primary)
                            Spacer()
                            if let url = directoryURL{
                                Button {
                                    NSWorkspace.shared.open(url)
                                } label: {
                                    Image(systemName: "folder.fill")
                                        .font(.body)
                                }
                            }
                            Button("选择...") {
                                showFileImporter = true
                            }
                        }
                        if directoryURL != nil {
                            Text("图片数量：\(selectedDirectoryImageCount)")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 2) 标签输入与管理
                GroupBox(label: Label("当前图像分类标签为互斥关系。编辑下方定义和标准以生成提示词。", systemImage: "tag")) {
                    ClassifierPromptEditor(imageSet: imageSet, selectedItem: $selectedItem, errorMessage: $errorMessage)
                }

                // 3) 开始处理按钮
                HStack {
                    Picker("数据集输出方式：", selection: $resultsIn) {
                        Text("Json")
                            .tag(DataSetResultType.json)
                        Text("Folder")
                            .tag(DataSetResultType.folder)
                    }
                    .pickerStyle(.automatic)
                    Spacer()
                    Button("开始处理数据") {
                        startProcessing()
                    }
                    .controlSize(.extraLarge)
                    // 当未选择目录或者标签为空时，禁止点击
                    .disabled(directoryURL == nil || errorMessage != nil)
                }

                // 4) 分割线
                Divider()

                // 5) 结果 / 错误展示
                GroupBox(label: Label("处理结果",
                                      systemImage: errorMessage == nil ? "checkmark.seal" : "xmark.seal.fill"))
                {
                    VStack(alignment: .leading, spacing: 8) {
                        if let errorMessage = errorMessage {
                            Text("处理失败：\(errorMessage)")
                                .foregroundColor(.red)
                        } else if let counters = results,
                                  let finalURL = directoryURL{
                            HStack {
                                Text("数据生成了！")
                                    .foregroundColor(.green)
                                Button {
                                    NSWorkspace.shared.open(finalURL)
                                } label: {
                                    Image(systemName: "folder.fill")
                                        .font(.body)
                                }
                            }
                            ForEach(counters, id:\.name){ counter in
                                HStack {
                                    Text("\(counter.name)[\(counter.total)]: ")
                                    ForEach(counter.labels.sorted(by: { $0.key < $1.key }), id: \.key) { name, count in
                                        Text("\(name)[\(count)], ")
                                    }
                                }
                            }
                        } else {
                            Text("尚未开始处理或没有结果")
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Spacer()
            }
            .padding()


            // 6) 处理数据时的 Loading 遮罩
            if isProcessing {
                // 半透明蒙层
                Color.black.opacity(0.25)
                    .edgesIgnoringSafeArea(.all)

                // 中心的ProgressView
                ProgressView(processingText)
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(.windowBackgroundColor))
                    )
                    .shadow(radius: 5)
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let folder):
                directoryURL = folder
            case .failure(let error):
                //MOError("读取文件夹失败了:\(error)")
                errorMessage = error.localizedDescription
            }
        }
        .navigationTitle("\(imageSet.title)")
        .padding(0)
        .onChange(of: directoryURL, initial: true) { oldValue, newValue in
            if let url = newValue{
                selectedDirectoryImageCount = countImages(in: url)
            }else{
                selectedDirectoryImageCount = 0
            }
            initUI()
        }
        .onChange(of: imageSet.generatePrompt, initial: true) { oldValue, newValue in
            if imageSet.labels.contains(where: {
                $0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                $0.definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                $0.criteria.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }){
                errorMessage = "请确保所有分类的标签名、定义和判断标准都已填写。"
            }else{
                MOLog("提示词发生变化了")
                errorMessage = nil
                let sorted = imageSet.labels
                //按照标签的先后顺序，即标签的创建时间排序
                    .sorted(by: {$0.timesMap < $1.timesMap})
                    .map({$0.label})
                let newTitle = sorted.joined(separator: "&")
                if imageSet.title != newTitle{
                    imageSet.title = newTitle
                }
            }
        }
    }
    
    private func countImages(in directory: URL) -> Int {
        do {
            let fileManager = FileManager.default
            let files = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            let exts = ["jpg", "jpeg", "png"]
            let imageFiles = files.filter { exts.contains($0.pathExtension.lowercased()) }
            return imageFiles.count
        } catch {
            MOLog("读取目录失败：\(error)")
            return 0
        }
    }
    
    private func initUI(){
        // 重置结果
        errorMessage = nil
        results = nil
    }

    // MARK: - 开始处理数据
    private func startProcessing() {
        initUI()
        guard let directoryURL = directoryURL else {
            errorMessage = "请先选择图片目录"
            return
        }
        guard !imageSet.generatePrompt.isEmpty else {
            errorMessage = "提示词为空，请检查"
            return
        }
        
        Task {
            // 显示Loading
            self.isProcessing = true
            //try await Task.sleep(for: .seconds(5))
            do {
                // 模拟耗时处理
                try await processing(folder: directoryURL, prompt: imageSet.generatePrompt)
            } catch {
                // 处理失败
                DispatchQueue.main.async {
                    self.errorMessage = error.localizedDescription
                }
            }
            self.isProcessing = false
        }
    }
    
    private func processing(folder: URL, prompt: String) async throws{
        guard folder.startAccessingSecurityScopedResource() else{
            throw MOError("没有权限读取目录内容")
        }
        defer {
            folder.stopAccessingSecurityScopedResource()
        }
        let start = Date.now
        processingText = "开始图片数据进行标注...."
        MOLog(start, processingText)
        MOLog(.now, "当前目录:\(folder.absoluteString)")
        let processor = ClassifierProcessor()
        let tagsStr = imageSet.labels.map({ $0.label })
        try await processor.processImages(folderURL: folder,
                                          resultInJson: self.resultsIn == .json,
                                          prompt: prompt,
                                          tags: tagsStr)
        { processIndex in
            ///标记过程显示
            processingText = "正在标记第\(processIndex)张图片，一共：\(selectedDirectoryImageCount)"
        } dataCompletion: { counters in
            // 回到主线程更新UI
            self.results = counters
            MOLog(.now, "目录的数据标注完成了，总计完成标注：\(counters.count)个集合")
            processingText = "将数据写入：annotations.json 成功"
        }
        
        let end = Date.now
        MOLog(end, "数据标注完成，累计耗时\(end.difference(accurate: .second, compareDate: start) ?? -1)")
    }
}

#Preview {
    ContentView(selectedItem: nil)
}
