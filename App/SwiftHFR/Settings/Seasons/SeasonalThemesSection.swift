import HFRStorage
import SwiftUI

// Port of Classes/PlusSettingsViewController.m (the theme_noel_disabled cell, shown while theme_noel_period, `:112-115`)
// @ 87fe0d1c. Differences (GAP-147): a pick between the user's theme, Noël soft and Noël abusé, and the two seasonal toggles
// of THEMES.md §1.
/// « Thèmes de saison » in Réglages › Thème, pick inside a season's window, the two toggles all year.
struct SeasonalThemesSection: View {
    @Bindable var model: SeasonalThemeModel

    var body: some View {
        ThemedSection("Thèmes de saison") {
            // The pick (usual / soft / abusé) only inside a season's window; outside it the two toggles are all there is (#1833).
            if model.isSelectable {
                Picker("Thème de saison", selection: Binding(get: { model.activeTheme }, set: { model.select($0) })) {
                    Text("Thème habituel").tag(SeasonalTheme?.none)
                    ForEach(SeasonalTheme.allCases.filter { $0.family == model.selectableFamily }) {
                        Text($0.title).tag(SeasonalTheme?.some($0))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Toggle("Thèmes de saison automatiques", isOn: $model.isAutomatic)
            Toggle("Animations de saison", isOn: $model.animationsEnabled)
        } footer: {
            Group {
                switch model.selectableFamily {
                case .samain?: Text(Self.samainFooter)
                case .some: Text(Self.noelFooter)
                case nil: Text(Self.outOfSeasonFooter)
                }
            }
        }
    }

    private static let outOfSeasonFooter = "Automatiques : le thème de saison s’active tout seul pendant sa période. "
        + "Sans animations, la neige ne tombe plus et rien ne traverse l’écran."

    private static let noelFooter = "Noël soft : neige légère et accent rouge sur le thème Legacy choisi à la main "
        + "(un thème de la galerie garde son accent). "
        + "Noël abusé : vert sapin, guirlande, sapin et cadeaux, identique en clair et en sombre, avec la neige, "
        + "et des objets de Noël qui traversent l’écran toutes les 10 à 20 minutes. "
        + "Jusqu’au 26 décembre ; ton thème revient ensuite. Sans animations, la neige ne tombe plus et rien ne traverse. "
        + "Sur le thème Legacy, rien ne s’active tout seul."

    private static let samainFooter = "Spooktober soft : clair et sombre, un peu de toile, un chandelier et une petite chauve-souris ; "
        + "un fantôme, une sorcière ou un éclair traversent l’écran de temps en temps. "
        + "Spooktober abusé : orange, noir et violet, identique en clair et en sombre. "
        + "Jusqu’au 31 octobre ; ton thème revient ensuite. Sans animations, plus rien ne traverse l’écran."
}

#Preview("Thèmes de saison") {
    Form { SeasonalThemesSection(model: SeasonalThemeModel(store: InMemorySettingsStore())) }
}
