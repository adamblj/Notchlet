import Foundation

/// Vidéos lues dans un navigateur (YouTube, Twitch…), par AppleScript et JavaScript.
///
/// Les navigateurs ne publient pas de notification comme Spotify : `MediaManager` les interroge
/// toutes les deux secondes. Notchlet demande à l'onglet actif de chaque fenêtre sa balise
/// `<video>` non muette, et lit le titre et la miniature que le site donne au système
/// (`navigator.mediaSession`), ou l'image d'aperçu de la page.
///
/// Permissions : Automatisation (une demande par navigateur), et une case à cocher une fois
/// dans le navigateur, « Autoriser JavaScript depuis les événements Apple ».
enum BrowserVideo {
    /// Navigateurs pris en charge et leur nom AppleScript. Arc et Firefox n'exécutent pas
    /// de JavaScript par AppleScript.
    static let browsers: [String: String] = [
        "com.google.Chrome": "Google Chrome",
        "com.brave.Browser": "Brave Browser",
        "com.microsoft.edgemac": "Microsoft Edge",
        "com.vivaldi.Vivaldi": "Vivaldi",
        "com.apple.Safari": "Safari",
    ]

    static func isBrowser(_ bundleID: String) -> Bool { browsers[bundleID] != nil }

    /// Vrai si le navigateur émet du son : Chrome et ses dérivés jouent le son dans un
    /// « helper » au même début d'identifiant, Safari dans le processus GPU de WebKit.
    static func isPlayingSound(_ bundleID: String, playing: Set<String>) -> Bool {
        if bundleID == "com.apple.Safari" { return playing.contains("com.apple.WebKit.GPU") }
        return playing.contains { $0.hasPrefix(bundleID) }
    }

    /// Onglet qui contient la vidéo : le navigateur, et la référence AppleScript de l'onglet.
    struct Target: Equatable {
        var bundleID: String
        var reference: String
    }

    /// Ce que l'onglet renvoie.
    struct State: Decodable, Equatable {
        var title: String
        var artist: String
        var position: Double
        /// 0 pour un direct, qui n'a pas de fin.
        var duration: Double
        var playing: Bool
        var artwork: String
    }

    struct Found: Equatable {
        var target: Target
        var state: State
    }

    // MARK: - JavaScript

    /// La vidéo qui joue, sinon la première prête. Les vidéos muettes (aperçus au survol,
    /// fonds animés) sont ignorées.
    private static let findVideo = #"const vs=[...document.querySelectorAll('video')].filter(x=>!x.muted);const v=vs.find(x=>!x.paused)||vs.find(x=>x.duration>0);"#

    static let readState = #"(()=>{"# + findVideo + #"if(!v)return '';const m=navigator.mediaSession&&navigator.mediaSession.metadata;const a=m&&m.artwork&&m.artwork.length?m.artwork[m.artwork.length-1].src:'';const og=document.querySelector('meta[property="og:image"]');return JSON.stringify({title:(m&&m.title)||document.title,artist:(m&&m.artist)||location.hostname.replace(/^www\./,''),position:v.currentTime,duration:isFinite(v.duration)?v.duration:0,playing:!v.paused,artwork:a||(og?og.content:'')})})()"#

    static let togglePlayback = #"(()=>{"# + findVideo + #"if(v){v.paused?v.play():v.pause()}return ''})()"#

    static func seek(to position: Double) -> String {
        #"(()=>{"# + findVideo + "if(v){v.currentTime=\(position)}return ''})()"
    }

    // MARK: - AppleScript

    /// Cherche une vidéo dans l'onglet actif de chaque fenêtre, et dans l'onglet déjà suivi
    /// (la vidéo continue quand on change d'onglet). Une ligne par onglet : référence, puis
    /// l'état en JSON, séparés par le caractère 31.
    static func scanScript(bundleID: String, remembered: String?) -> String? {
        guard let name = browsers[bundleID] else { return nil }
        let isSafari = bundleID == "com.apple.Safari"
        let run = { (tab: String) in
            isSafari ? "do JavaScript \"\(escaped(readState))\" in \(tab)"
                     : "execute \(tab) javascript \"\(escaped(readState))\""
        }
        let append = "if r is not missing value and r is not \"\" then set out to out & tabRef & (character id 31) & r & (character id 10)"
        let rememberedBlock = remembered.map { reference in
            """
              try
                set tabRef to "\(reference)"
                set r to \(run(reference))
                \(append)
              end try
            """
        } ?? ""
        // Safari ne donne pas d'identifiant aux onglets : on garde leur numéro.
        let reference = isSafari
            ? "\"tab \" & (index of t) & \" of window id \" & (id of w)"
            : "\"tab id \" & (id of t) & \" of window id \" & (id of w)"
        return """
        set out to ""
        tell application "\(name)"
        \(rememberedBlock)
          repeat with w in windows
            try
              set t to \(isSafari ? "current tab" : "active tab") of w
              set tabRef to \(reference)
              set r to \(run("t"))
              \(append)
            end try
          end repeat
        end tell
        return out
        """
    }

    /// Exécute une commande JavaScript dans l'onglet suivi.
    static func commandScript(_ javaScript: String, in target: Target) -> String? {
        guard let name = browsers[target.bundleID] else { return nil }
        let command = target.bundleID == "com.apple.Safari"
            ? "do JavaScript \"\(escaped(javaScript))\" in \(target.reference)"
            : "execute \(target.reference) javascript \"\(escaped(javaScript))\""
        return "tell application \"\(name)\" to \(command)"
    }

    /// Le JavaScript passe dans une chaîne AppleScript : on y protège \ et ".
    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    // MARK: - Lecture du résultat

    static func parse(_ output: String, bundleID: String) -> [Found] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\u{1F}", maxSplits: 1).map(String.init)
            guard parts.count == 2,
                  let state = try? JSONDecoder().decode(State.self, from: Data(parts[1].utf8))
            else { return nil }
            return Found(target: Target(bundleID: bundleID, reference: parts[0]), state: state)
        }
    }

    /// Une vidéo qui joue passe avant une vidéo en pause, et l'onglet déjà suivi avant les autres.
    static func best(_ found: [Found], preferring target: Target?) -> Found? {
        found.first { $0.state.playing && $0.target == target }
            ?? found.first { $0.state.playing }
            ?? found.first { $0.target == target }
            ?? found.first
    }
}
