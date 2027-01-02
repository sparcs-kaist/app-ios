//
//  File.swift
//  BuddyPreviewSupport
//
//  Created by Soongyu Kwon on 14/02/2026.
//

#if DEBUG
import BuddyDomain

public extension AraPostAuthor {
    static var previewAuthor: AraPostAuthor {
        AraPost.mock.author
    }
}
#endif
