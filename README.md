# Rainmeter SooperHUD

Eine Sammlung von modularen Rainmeter-Skins im einheitlichen Look: halbtransparenter Hintergrund, IBM Plex, weiße Icons und überall unten rechts ein Zahnrad für die Einstellungen. Gedacht für ein schmales Zusatzdisplay (in meinem Fall Corsair Xeneon Edge), aber jedes Skin läuft auch einzeln.

![SooperHUD auf dem Zusatzdisplay](screen1.jpg)

![Alle Skins im Überblick](screen2.png)

## Die Skins

| Skin | Was es kann |
|---|---|
| **StreamAmp** | Live-TV (HLS) und Internetradio (über VLC) in einem Fenster, mit Visualisierungen, Pause, Zurückspulen, Timeshift und Senderliste |
| **ToDo** | Aufgabenliste mit Reitern, Details beim Überfahren, wichtigen Aufgaben (Warndreieck, optional pulsierend), Bearbeiten, Papierkorb und animiertem Erledigen |
| **RSSFeed** | RSS-/Atom-Reader mit Reitern pro Feed |
| **IntuitiveKeys** | Stoppuhr für intuitive Animation ("Im Kopfkino vorrendern :) ): Zeit als `mm:ss:ff`, Keyframes statt Runden, wählbare Bildrate |
| **SysMon** | RAM-Auslastung und Top-5-Prozesse |
| **CPULoad, GPULoad** | Auslastung und Temperatur als Graph |
| **FanMon, FanMon2, GPUMon** | Lüfterdrehzahlen und GPU-Temperatur/-Speicher |

## Voraussetzungen

- Windows 10/11 und [Rainmeter](https://www.rainmeter.net) 4.5 oder neuer
- **StreamAmp:** [VLC](https://www.videolan.org) (Radio) sowie das Plugin [PluginWebView](https://github.com/khanhas/PluginWebView) mit dem WebView2 Runtime (Video)
- **SysMon-Skins:** für Temperaturen und Lüfter optional [HWiNFO](https://www.hwinfo.com) (Registry-Ausgabe aktivieren), sonst nur CPU-Last und RAM

## Installation

1. Den Ordner nach `Dokumente\Rainmeter\Skins\` kopieren, z. B. als `SooperHUD`.
2. Rainmeter öffnen und die Skins laden (Aktualisieren, dann im Skin-Fenster auswählen).
3. Die Schriften in `@Resources\Fonts` lädt Rainmeter selbst. Falls sie fehlen, einmal installieren.
4. Einstellungen, Sender und Feeds lassen sich über das Zahnrad im jeweiligen Skin ändern. Eigene Daten (Aufgaben, Reiter) entstehen beim Benutzen und werden nicht ins Repository übernommen.

Die Oberfläche ist deutsch.

## Hinweise

- Die mitgelieferten Sender und Feeds (u. a. ARD, ZDF, Deutschlandfunk, FIP, SomaFM, Spiegel, Golem) sind nur Beispiele. Die Adressen gehören den Anbietern und können sich ändern.

## Herkunft und Lizenz

ToDo und RSSFeed basieren ursprünglich auf Skins von Alperen Ozlu (ToDo) bzw. Ragingwasabi (RSSFeed) und wurden stark erweitert. Alle anderen Skins sind eigene Entwicklungen.

© 2026 Johannes Stahl. Lizenz: [GPL-3.0](LICENSE). Schriften und Bibliotheken von Dritten behalten ihre Lizenz, siehe [NOTICE.md](NOTICE.md).

---

**English:** A set of Rainmeter skins with a unified dark design (StreamAmp for live TV and radio, ToDo, RSSFeed, IntuitiveKeys and hardware monitors). Copy the folder to `Documents\Rainmeter\Skins\`, load the skins in Rainmeter; StreamAmp needs VLC and the PluginWebView plugin. The UI is German. Licensed under GPL-3.0.
