# Installation avec Homebrew, depuis ce dépôt :
#   brew tap sami-krm/notchlet https://github.com/sami-krm/Notchlet
#   brew install --cask notchlet
# `scripts/build-release.sh` met à jour la version et l'empreinte à chaque paquet.
cask "notchlet" do
  version "1.7.0"
  sha256 "693a87fe64dbdc8b1729f56ac001118fca60b2c339fe3b4eb74bd50108f728d2"

  url "https://github.com/sami-krm/Notchlet/releases/download/v#{version}/Notchlet-#{version}.zip"
  name "Notchlet"
  desc "Dynamic Island for the notch"
  homepage "https://github.com/sami-krm/Notchlet"

  # L'app se met à jour elle-même (Réglages > À propos) : Homebrew ne la remplace pas d'office.
  auto_updates true
  depends_on macos: :ventura

  app "Notchlet.app"

  zap trash: "~/Library/Preferences/com.samikrim.Notchlet.plist"

  # L'app est signée en ad hoc, sans notarisation : macOS bloque son premier lancement.
  caveats <<~EOS
    Notchlet is not notarized by Apple. To open it the first time, either:
      - System Settings > Privacy & Security > Open Anyway, or
      - xattr -dr com.apple.quarantine #{appdir}/Notchlet.app
  EOS
end
