//
//  ClassifierPromptEditor.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/4/17.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI
import MKCoreTypes
import SwiftData

// MARK: - 子视图: 单个分类编辑区域

/// 用于编辑单个 Category 信息的视图
fileprivate struct CategoryEditView: View {
    @Bindable var category: ImageClassifierLabel // 绑定到外部的 Category 数据
    @FocusState private var isCriteriaEditorFocused: Bool // 控制判断标准 TextEditor 的焦点
    @FocusState private var isLabelFocused: Bool       // 控制标签名 TextField 的焦点
    var body: some View {
        // 使用 GroupBox 提供标准的 macOS 容器样式，标题显示标签名
        VStack(alignment: .leading, spacing: 10) { // 垂直排列内部元素
            // 标签名编辑行
            HStack {
                Text("标签名称:")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                TextField("输入标签名", text: $category.label) // 绑定到 category.label
                    .textFieldStyle(.plain) // macOS 风格的朴素输入框
                    .focused($isLabelFocused) // 关联焦点状态
            }
            .padding(.bottom, 5) // 底部留少许空间
            
            Divider() // 分隔线
            
            // 定义编辑区域
            VStack(alignment: .leading, spacing: 4) {
                Text("定义：").font(.subheadline).foregroundColor(.secondary)
                TextEditor(text: $category.definition) // 绑定到 category.definition
                    .frame(height: 60) // 固定高度
                    .border(Color.gray.opacity(0.2), width: 1) // 添加边框
                    .cornerRadius(4) // 圆角
            }
            
            // 判断标准编辑区域
            VStack(alignment: .leading, spacing: 4) {
                Text("判断标准（每行一条）：").font(.subheadline).foregroundColor(.secondary)
                TextEditor(text: $category.criteria) // 绑定到 category.criteria
                    .frame(minHeight: 100, maxHeight: .infinity) // 允许灵活的高度，撑满可用空间
                    .border(Color.gray.opacity(0.2), width: 1) // 添加边框
                    .cornerRadius(4) // 圆角
                    .focused($isCriteriaEditorFocused) // 关联焦点状态
            }
        }
        .padding(.top, 5) // GroupBox 内容顶部内边距
        .onTapGesture { // 点击 GroupBox 空白区域时取消焦点
            isCriteriaEditorFocused = false
            isLabelFocused = false
        }
        .frame(maxHeight: .infinity, alignment: .top) // 允许 GroupBox 垂直伸展
    }
}

// MARK: - 子视图: 提示词弹出窗口 (Sheet) 内容

/// 用于在 Sheet 中显示生成的提示词的视图
fileprivate struct PromptSheetView: View {
    let prompt: String                 // 要显示的提示词文本
    @Binding var isPresented: Bool     // 绑定到控制 Sheet 显示的状态变量
    @State private var showAlert = false
    @State private var alertMessage = ""
    
    var body: some View {
        VStack(spacing: 15) { // 垂直排列 Sheet 内容
            Text("预览提示词")
                .font(.title2) // 标题
            
            // 可滚动的提示词文本区域
            ScrollView {
                Text(prompt)
                    .font(.system(.body, design: .monospaced)) // 等宽字体显示代码/提示词
                    .frame(maxWidth: .infinity, alignment: .leading) // 宽度撑满，左对齐
                    .padding() // 内边距
                    .background(Color(.textBackgroundColor)) // 标准文本背景色
                    .cornerRadius(8) // 圆角
                    .overlay( // 添加边框
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
            }
            // 底部按钮行
            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    let result = NSPasteboard.general.setString(prompt, forType: .string)
                    alertMessage = result ? "复制成功 ✅" : "复制失败 ❌"
                    showAlert = true
                } label: {
                    Text("复制")
                }
                
                // 关闭按钮
                Button("关闭") {
                    isPresented = false // 设置绑定状态为 false 以关闭 Sheet
                }
                .buttonStyle(.borderedProminent) // 强调关闭按钮
                .keyboardShortcut(.cancelAction) // 允许按 Esc 键关闭
            }
        }
        .padding() // Sheet 内容的整体内边距
        .alert(isPresented: $showAlert) {
            Alert(title: Text(alertMessage))
        }
    }
}


// MARK: - 主视图: 提示词编辑器

/// 编辑图像分类标签并生成提示词的主视图
struct ClassifierPromptEditor: View {
    @Environment(\.modelContext) private var modelContext
    // 存储生成的提示词
    @Bindable var imageSet: ImageSet
    @Binding var selectedItem: String?
    // 控制提示词 Sheet 是否显示
    @Binding var errorMessage: String?
    @State var isShowingPromptSheet = false
    
    var body: some View {
        VStack { // 垂直布局主界面
            // 水平排列两个分类编辑区域
            HStack(alignment: .top, spacing: 15) { // 顶部对齐，设置间距
                ForEach(imageSet.labels) { tag in // 遍历绑定数据
                    CategoryEditView(category: tag) // 显示每个分类的编辑视图
                        .frame(maxWidth: .infinity) // 每个编辑视图占据一半宽度
                }
            }
            .frame(maxHeight: .infinity) // 允许 HStack 填充垂直空间
            
            Divider().padding(.vertical, 5) // 分隔线
            
            // 底部按钮区域
            HStack {
                // 新增：附加判断要求输入区域
                VStack(alignment: .leading, spacing: 4) {
                    Text("附加判断要求（可选）：").font(.subheadline).foregroundColor(.secondary)
                    TextEditor(text: $imageSet.additionPrompt)
                        .frame(height: 100) // 固定高度
                        .border(Color.gray.opacity(0.2), width: 1) // 添加边框
                        .cornerRadius(4) // 圆角
                }
                .padding(.bottom, 10) // 底部留些空间
                // 如果按钮被禁用（即存在未填写的字段），显示提示信息
                VStack {
                    Button("提示词\n预览") {
                        // 如果成功生成提示词，则显示 Sheet
                        if !imageSet.generatePrompt.isEmpty && !imageSet.generatePrompt.hasPrefix("错误") {
                            isShowingPromptSheet = true
                        } else if imageSet.generatePrompt.hasPrefix("错误") {
                            // 如果生成失败（例如所有标签都为空），可以在控制台打印错误
                            errorMessage = imageSet.generatePrompt
                        }
                    }
                    
                    Button("保存") {
                        do{
                            modelContext.insert(imageSet)
                            try modelContext.save()
                            MOLog("提示词模版保存成功了")
                            selectedItem = imageSet.setId.uuidString
                        }catch let saveError{
                            MOError("保存提示词出错：\(saveError.localizedDescription)")
                        }
                    }
                    .buttonStyle(.accessoryBarAction)
                }
                .buttonStyle(.link) // 强调按钮样式
                .controlSize(.large) // 按钮尺寸
                .disabled(errorMessage != nil)

            }
            .frame(maxWidth: .infinity)
        }
        .padding() // 主 VStack 的内边距
        // 附加 Sheet 修改器，当 isShowingPromptSheet 为 true 时显示
        .sheet(isPresented: $isShowingPromptSheet) {
            // Sheet 的内容视图
            PromptSheetView(prompt: imageSet.generatePrompt, isPresented: $isShowingPromptSheet)
        }
    }
}

//#Preview {
//    ContentView(selectedItem: nil)
//}
