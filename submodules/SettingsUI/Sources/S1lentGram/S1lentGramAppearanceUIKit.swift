import UIKit

/// UIKit bridge for applying the persisted S1lentGram accent to native controls.
public extension S1lentGramRGBColor {
    var uiColor: UIColor {
        UIColor(
            red: CGFloat(self.red),
            green: CGFloat(self.green),
            blue: CGFloat(self.blue),
            alpha: 1.0
        )
    }
}

public extension S1lentGramAppearance {
    var uiAccentColor: UIColor {
        self.accent.uiColor
    }
}
