//
//  RecommandBtn.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/6/4.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI
import MKCoreTypes
import MKServiceKit

enum RecommandOperation: Identifiable{
    var id: String {
        switch self {
        case .addRemainder(let title, let time, _):
            return "add-\(title)-\(time.timeIntervalSince1970)"
        case .searching(let keywords, _):
            return "search-\(keywords.joined(separator: "-"))"
        case .none(_):
            return "none"
        }
    }
    var cost: Int{
        switch self {
        case .addRemainder(_, _, let cost):
            return cost
        case .searching(_, let cost):
            return cost
        case .none(let cost):
            return cost
        }
    }
    ///添加提醒
    case addRemainder(title: String, time: Date, cost: Int)
    ///搜索关键词
    case searching(keywords: [String], cost: Int)
    case none(cost: Int)
}
struct RecommandBtn: View {
    enum RecommandState{
        case done
        case none
        case fail
        
        @ViewBuilder
        func getIcon () -> some View{
            switch self {
            case .done:
                Image(systemName: "checkmark.circle")
                    .font(.body)
            case .none:
                EmptyView()
            case .fail:
                Image(systemName: "xmark.circle")
                    .font(.body)
            }
        }
    }
    var recommand: RecommandOperation
    @State private var recommandState: RecommandState = .none
    var body: some View {
        HStack {
            switch recommand {
            case .addRemainder(let title, let time, _):
                Text(title)
                    .frame(maxWidth: .infinity)
                VStack {
                    Text(time.toLocalDateStr(withoutYear: false))
                    Button {
                        recommandState = .none
                        Task {
                            do {
                                try await                             ServiceKit.shared.addReminder(title: title, dueDate: time)
                                recommandState = .done
                            } catch {
                                recommandState = .fail
                            }
                        }
                    } label: {
                        HStack(spacing: 0) {
                            Text("加个提醒")
                            recommandState.getIcon()
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .kerning(1.2)
                .padding(10)
                .frame(width: 120)
                .background(.gray.opacity(0.15), in: .rect(cornerRadius: 5))
                .textSelection(.enabled)
            case .searching(let keywords, _):
                ChipsView(tags: keywords) { tag, isSelected in
                    ChipView(tag, isSelected: isSelected)
                } didChangeSelection: { selection in
                    MOLog(selection.joined())
                }
                .frame(maxWidth: .infinity)
            case .none:
                EmptyView()
            }
        }
        .padding([.top, .trailing, .leading], 10)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .background(.gray.opacity(0.1), in: .rect(cornerRadius: 20))
        .overlay(alignment: .bottomTrailing) {
            // 右下角显示执行时间
            Text("执行时间：\(recommand.cost)秒")
                .font(.caption2)
                .foregroundColor(.gray)
                .padding(5)
        }
    }
    
    @ViewBuilder
    func ChipView(_ tag: String, isSelected: Bool) -> some View{
        HStack(spacing: 10) {
            Text(tag)
                .font(.callout)
                .foregroundStyle(isSelected ? .white : Color.primary)
            
            if isSelected{
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            ZStack {
                Capsule()
                    .fill(.background)
                    .opacity(!isSelected ? 1: 0)
                Capsule()
                    .fill(.green.gradient)
                    .opacity(isSelected ? 1: 0)
            }
        }
    }
}

//#Preview {
//    RecommandBtn()
//}
///用户提醒的事项以及时间
struct URemainder : Sendable, Codable{
    var rdate: Date
    var title: String
    init() {
        self.rdate = .now
        self.title = ""
    }
}


struct ChipsView<Content: View, Tag: Equatable>: View where Tag: Hashable{
    var spacing: CGFloat = 10
    var tags: [Tag]
    @ViewBuilder var content : (Tag, Bool) -> Content
    
    var didChangeSelection: ([Tag]) -> ()
    @State private var selectionTags: [Tag] = []
    var body: some View {
        CustomChipLayout(spacing: spacing){
            ForEach(tags, id: \.self) { tag in
                content(tag, selectionTags.contains(tag))
                    .contentShape(.rect)
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)){
                            if selectionTags.contains(tag){
                                selectionTags.removeAll(where: {$0 == tag})
                            }else{
                                selectionTags.append(tag)
                            }
                        }
                        
                        didChangeSelection(selectionTags)
                    }
            }
        }
    }
}

fileprivate struct CustomChipLayout: Layout {
    var spacing: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        return .init(width: width, height: maxHeight(proposal: proposal, subviews: subviews))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var origin = bounds.origin
        for subview in subviews{
            let fitSize = subview.sizeThatFits(proposal)
            
            if (origin.x + fitSize.width) > bounds.maxX {
                origin.x = bounds.minX
                origin.y += fitSize.height + spacing
                
                subview.place(at: origin, proposal: proposal)
                origin.x += fitSize.width + spacing
                
            }else{
                subview.place(at: origin, proposal: proposal)
                origin.x += fitSize.width + spacing
            }
        }
    }
    
    private func maxHeight(proposal: ProposedViewSize, subviews: Subviews) -> CGFloat{
        var origin: CGPoint = .zero
        for subview in subviews{
            let fitSize = subview.sizeThatFits(proposal)
            
            if (origin.x + fitSize.width) > (proposal.width ?? 0) {
                origin.x = 0
                origin.y += fitSize.height + spacing
                
                origin.x += fitSize.width + spacing
                
            }else{
                origin.x += fitSize.width + spacing
            }
            
            if subview == subviews.last{
                origin.y += fitSize.height
            }
        }
        
        return origin.y
    }
}
