//
//  ConcernWords.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/6/6.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI

struct UConcernKeywords: Codable, Sendable {
    var keywords: [String] = []
    //var reason: String = ""
}

struct ImageKeywords: Codable, Sendable {
    var keywords: [String] = []
    //var reason: String = ""
}


struct ConcernWords: View {
    @Binding var response: UConcernKeywords
    var body: some View {
        HStack(spacing: 5) {
            ForEach(response.keywords, id: \.self){ word in
                Text(word)
                    .multilineTextAlignment(.leading)
                    .kerning(1.2)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                    .textSelection(.enabled)
            }
        }
    }
}
