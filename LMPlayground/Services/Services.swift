//
//  Services.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/3/18.
//  Copyright © 2025 Tim. All rights reserved.
//

import MKServiceKit
import MKDataKit
import MKCoreTypes
import Foundation
import CoreLocation
import CoreImage

extension ServiceKit{
    public func generateBase64Str(imageUrl: URL) throws -> String {
        let allowedExtensions = ["png", "jpg", "jpeg"]
        let fileExtension = imageUrl.pathExtension.lowercased()
        
        guard allowedExtensions.contains(fileExtension) else {
            throw MOError("不支持的文件类型:\(fileExtension)")
        }
        
        let imageData = try Data(contentsOf: imageUrl)
        
        return try generateBase64Str(imageData: imageData, ext: fileExtension)
    }
    
    public func generateBase64Str(imageData: Data, ext: String) throws -> String {
        
        let base64String = imageData.base64EncodedString()
        let mimeType = ext == "png" ? "image/png" : "image/jpeg"
        
        return "data:\(mimeType);base64,\(base64String)"
    }
    
    public func getFileInfo(url: URL) throws -> (name: String, created: Date) {
        let resourceValues = try url.resourceValues(forKeys: [
                    .creationDateKey,
                    .contentModificationDateKey,
                    .fileSizeKey,
                    .nameKey
                ])
        let name = resourceValues.name ?? url.lastPathComponent
        let creationDate = resourceValues.creationDate ?? .now
//        let modificationDate = resourceValues.contentModificationDate
//        let fileSize = resourceValues.fileSize.map { Int64($0) }
        return (name: name, created: creationDate)
    }
    //获取图片的基本信息
    public func getImageInfo(imageData: Data) throws ->(width: Int, height: Int, created: Date?, location: CLLocationCoordinate2D?){
        let exif = try imageData.extractEXIF()
        
        guard let width = exif.pixelWidth, let height = exif.pixelHeight else{
            throw MOError("获取图片的长宽信息出错了，请检查数据是否正确")
        }
        MOLog("--- EXIF 数据 ---")
        var creationDate: Date?
        if let dateTime = exif.dateTimeOriginal {
            creationDate = dateTime
            MOLog("拍摄日期时间: \(dateTime.ISO8601Format())")
        }
        var location: CLLocationCoordinate2D?
        if let lat = exif.latitude, let lon = exif.longitude {
            MOLog("纬度: \(lat)")
            MOLog("经度: \(lon)")
            if let alt = exif.altitude {
                MOLog("海拔: \(alt)m")
            }
            location = .init(latitude: lat, longitude: lon)
        }
        if let gpsTime = exif.gpsDateTimeStamp {
             let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = .medium
            displayFormatter.timeZone = TimeZone(secondsFromGMT: 0) // 显示为UTC
            MOLog("GPS 时间戳 (UTC): \(displayFormatter.string(from: gpsTime))")
        }
        
        MOLog("图像宽度 (像素): \(width)")
        MOLog("图像高度 (像素): \(height)")
        
        return (width: width, height: height, created: creationDate, location: location)
    }
    
}
