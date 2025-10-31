//
//  Services4Vision.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/5/14.
//  Copyright © 2025 Tim. All rights reserved.
//

import SwiftUI
import Foundation
import MKServiceKit
import MKCoreTypes
import Vision

extension ServiceKit{
    func getImageOCRResutls(imageData: Data) async throws -> [String]{
        var ocrRequest = RecognizeTextRequest(.revision3)
        ocrRequest.automaticallyDetectsLanguage = true
        ocrRequest.usesLanguageCorrection = true
        
        ocrRequest.recognitionLevel = .accurate
        
        let resuts = try await ocrRequest.perform(on: imageData)
        
        var texts : [String] = []
        
        for observation in resuts {
            if let txt = observation.topCandidates(1).first?.string {
                MOLog("OCR: \(txt)")
                let newTxt = txt.trimmingCharacters(in: .whitespacesAndNewlines)
                texts.append(newTxt)
            }
        }
        
        MOLog("累计OCR行数:\(texts.count)")
        return texts
    }
}
