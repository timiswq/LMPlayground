//
//  ImageItem.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/3/28.
//  Copyright © 2025 Tim. All rights reserved.
//
import SwiftData
import Foundation
import MKCoreTypes
import CoreLocation

@Model
class ImageItem {
    //#Unique<ImageItem>([\.dataMD5])
    @Attribute(.unique)
    var dataMD5: String
    
    var base64Str: String
    
    var timestamp: Date
    var title: String
    
    @Attribute(.externalStorage)
    var data: Data

    var created: Date
    
    var latitude: Double?
    var longitude: Double?
    //未知名称
    var address: String?
    
    var width: Int = 0
    var height: Int = 0
    
    @Transient
    var location: CLLocationCoordinate2D?{
        get{
            if let latitude, let longitude{
                return .init(latitude: latitude, longitude: longitude)
            }else{
                return nil
            }
        }
        set{
            latitude = newValue?.latitude
            longitude = newValue?.longitude
        }
    }
    
    init(timestamp: Date = .now, title: String, data: Data, base64: String) {
        self.timestamp = timestamp
        self.title = title
        self.data = data
        self.base64Str = base64
        self.dataMD5 = data.md5String()
        self.created = .now
    }
}
