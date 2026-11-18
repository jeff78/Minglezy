# Architecture Minglezy macOS

## 1. Vision Générale
L'application macOS sera développée en utilisant **SwiftUI** pour l'interface utilisateur, tout en réutilisant le maximum de logique métier existante dans le package `MinglezyKit`. L'objectif est d'offrir une expérience "Desktop-first" avec une navigation à trois panneaux.

## 2. Stack Technique
- **UI Framework :** SwiftUI (pour la réactivité et l'intégration native).
- **Architecture :** MVVM-C (Model-View-ViewModel-Coordinator). Le Coordinator gérera la navigation complexe entre les différents modules.
- **Core Logic :** Réutilisation de `MinglezyKit` pour la gestion de CloudKit, du moteur de recherche, des calculs et des modèles de données.
- **Navigation :** Une structure de type `NavigationSplitView` adaptée pour gérer les trois panneaux (Sidebar, Content, Detail).

## 3. Structure du Projet
Le dossier `MinglezyMac` contiendra :
- `Models/` : Modèles spécifiques à macOS (si nécessaire).
- `ViewModels/` : ViewModels pour chaque vue principale, communiquant avec `MinglezyKit`.
- `Views/` : Vues SwiftUI découpées par module (Folders, Notes, Tasks, Search).
- `Coordinators/` : Gestion de la navigation et de la logique de transition.
- `Services/` : Services spécifiques à macOS (notifications, raccourcis clavier).

## 4. Stratégie de Réutilisation
- **MinglezyKit :** Source de vérité pour les données et la synchronisation.
- **UI Components :** Création d'une bibliothèque de composants réutilisables (Boutons, Listes, Cartes) pour assurer la cohérence visuelle avec la version iOS.

## 5. Plan de Navigation (3 Panneaux)
1. **Sidebar :** Navigation principale (Dossiers, Notes, Tâches, Recherche) + Favoris.
2. **Content :** Liste dynamique d'éléments filtrables/triables.
3. **Detail :** Zone d'édition ou de visualisation détaillée.
