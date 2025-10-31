//
//  ContentView.swift
//  MacOSMAgents
//
//  Created by Qing Wang on 2025/3/18.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI
import SwiftData
import MKCoreTypes
import MKServiceKit
import MKAPIClientKit

struct ContentView: View {
    enum TabType{
        case imageItem
        case imageSet
    }
    @Environment(\.modelContext) private var modelContext
    @State var selectedItem: String?
    @State var showFileImporter: Bool = false
    @State var tabType: TabType = .imageItem
    
    @Query(sort: [.init(\ImageItem.timestamp, order: .reverse)], animation: .default) private var items: [ImageItem]
    @Query(sort: [.init(\ImageSet.timestamp, order: .reverse)], animation: .default) private var itemSets: [ImageSet]
    
    @State var localModels: [LMModel] = []
    var body: some View {
        NavigationSplitView() {
            TabView(selection: $tabType) {
                Tab("数据集", systemImage: "folder", value: .imageSet) {
                    List(itemSets, selection: $selectedItem) { itemSet in
                        Text("\(itemSet.hasChanges ? "*" : "")\(itemSet.title)")
                            .tag(itemSet.setId.uuidString)
                            .contextMenu {
                                Button("删除") {
                                    MOLog("删除\(itemSet.title)")
                                    modelContext.delete(itemSet)
                                    try? modelContext.save()
                                }
                            }
                    }
                }

                Tab("单图", systemImage: "photo", value: .imageItem) {
                    List(items, selection: $selectedItem) { item in
                        Text("\(item.title)")
                            .tag(item.dataMD5)
                            .contextMenu {
                                Button("删除") {
                                    MOLog("删除\(item.dataMD5)")
                                    if selectedItem == item.dataMD5 {
                                        selectedItem = nil
                                    }
                                    modelContext.delete(item)
                                    try? modelContext.save()
                                }
                            }
                    }
                }
            }
            .tabViewStyle(.grouped)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            .toolbar {
                switch tabType {
                case .imageItem:
                    ToolbarItem {
                        Button(action: addItem) {
                            Label("Add Item", systemImage: "photo.badge.plus")
                        }
                    }
                case .imageSet:
                    ToolbarItem {
                        Button(action: addItemSet) {
                            Label("目录标注", systemImage: "plus.rectangle.on.folder")
                        }
                    }
                }
            }
        } detail: {
            switch tabType {
            case .imageItem:
                let item = items.first(where: {$0.dataMD5 == selectedItem})
                ImageView(localModels: $localModels, selectedItem: $selectedItem, imageItem: item)
            case .imageSet:
                if let selectedItem{
                    if let imageSet = itemSets.first(where: {$0.setId == UUID(uuidString: selectedItem)}){
                        TrainingSetProcessorView(imageSet: imageSet, selectedItem: $selectedItem)
                    }else{
                        HStack{
                            Button(action: addItemSet) {
                                Label("目录标注", systemImage: "plus.rectangle.on.folder")
                            }
                        }
                        .controlSize(.large)
                    }
                }
            }
        }
        .frame(minWidth: 1024, minHeight: 768)
        .task {
            do{
                MOLog("开始扫描本地的可用模型：")
                let models = try await APIClientKit.shared.getLocalModels()
                self.localModels = models
                MOLog("本地可用模型：\(models.count)")
            }catch {
                MOLog("获取本地模型列表出错了：\(error)")
            }

        }
    }

    private func addItem() {
        selectedItem = nil
    }
    
    private func addItemSet(){
        modelContext.rollback()
        selectedItem = nil
        let newSet = ImageSet()
        modelContext.insert(newSet)
        self.selectedItem = newSet.setId.uuidString
    }
}

#Preview {
    ContentView()
        .modelContainer(for: ImageSet.self)
}
