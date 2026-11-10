import MinglezyCore
import SwiftUI

extension BiometryKind {
    /// Le nom que le système donne à cette biométrie. Il reste « Face ID » presque partout, mais Apple le traduit
    /// dans certaines langues, comme « 面容 ID » en chinois simplifié (décision D142).
    var name: String {
        switch self {
        case .faceID: String(localized: "Face ID", bundle: .module, comment: "Nom de la biométrie selon Apple")
        case .touchID: String(localized: "Touch ID", bundle: .module, comment: "Nom de la biométrie selon Apple")
        case .opticID: String(localized: "Optic ID", bundle: .module, comment: "Nom de la biométrie selon Apple")
        case .none: ""
        }
    }
}
