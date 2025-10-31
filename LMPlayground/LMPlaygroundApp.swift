//
//  LMPlaygroundApp.swift
//  LMPlayground
//  用于本地图片识别大模型测试
//  Created by Qing Wang on 2025/10/31.
//

import SwiftUI
import SwiftData

///需要再/Services/APIs/LocalLLMAPI.swift中配置符合OpenAI的API地址
@main
struct LMPlaygroundApp: App {
    @State private var lbsHelper = LBSManager()
    
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            ImageItem.self,
            ImageSet.self
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        do {
            let container =  try ModelContainer(for: schema, configurations: [modelConfiguration])
            container.mainContext.autosaveEnabled = false
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(lbsHelper)
        }
        .modelContainer(sharedModelContainer)
    }
}
