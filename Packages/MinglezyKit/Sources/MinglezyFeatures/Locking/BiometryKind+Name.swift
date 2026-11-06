import MinglezyCore
import SwiftUI

extension BiometryKind {
    /// Le nom que le système donne à cette biométrie. Ces noms ne se traduisent pas.
    var name: String {
        switch self {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        case .opticID: "Optic ID"
        case .none: ""
        }
    }
}
