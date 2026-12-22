import Foundation
import WidgetKit

extension AppModell {
    /// Lämnar favoriterna till widgeten när något har ändrats.
    func delaFavoriter() {
        let nya = Favorit.alla(ur: UserDefaults.standard.dictionaryRepresentation(), forut: Delat.favoriter) { nyckel in
            omraden.first { $0.nyckel == nyckel }?.visningsnamn
        }
        guard nya != Delat.favoriter else { return }
        Delat.favoriter = nya
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Färska tider på hemskärmen när man lämnar appen.
    func uppdateraWidget() {
        if !Delat.favoriter.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
    }
}
