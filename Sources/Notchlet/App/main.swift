import AppKit

// Point d'entrée. L'icône du Dock dépend du réglage « Afficher dans le Dock » (voir AppDelegate).
let app = NSApplication.shared
// Ce fichier s'exécute sur le thread principal, mais le compilateur ne peut pas le déduire.
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
