# Percepta auf dem iPhone

Deutsche Testfassung für iPhone ab iOS 18. Die App startet ohne Anmeldung. [Prüfstand und Einsatzgrenzen](ABNAHME.md) gelten auch für signierte Builds. Die App gibt keine Verkehrssituation frei.

## Per Sprache starten

Beim ersten Öffnen erklärt eine Startansage die Bedienung. In der App mit zwei Fingern einmal tippen, mit VoiceOver zweimal. Alternativ den Siri-Kurzbefehl „Sprich mit Percepta“ verwenden. Nach dem Signal „Hilfe“, „Lesebeispiel“ oder „Einkaufsliste“ sagen. Für das kostenpflichtige Gespräch „Livegespräch“ sagen und die Freigabe anhören. Nur „Live starten“ schaltet die Übertragung im Sprachdialog ein. [Sprachbefehle, Grenzen und reale Tests](SPRACHABNAHME.md).

## Direkt ausprobieren

1. **Vorlesen → Beispielkarte lesen.** Das iPhone erzeugt ein Bild mit einer Speisekarte und liest es mit Vision. Eine Zeile antippen oder den ganzen Text hören. „Bild und Ergebnis verwerfen“ entfernt die aktuelle Ansicht.
2. **Unterwegs.** Als Ziel „Markt Nord“ eintragen. In „Orte und Notizen“ einen befristeten Hinweis für dieses Ziel anlegen. Reise pausieren, App schließen und wieder öffnen. Beim Wechsel zu „Markt Süd“ darf der Hinweis nicht mehr erscheinen. Nur eigene bestätigte Punkte gelten als Erinnerung. Die aktuelle Position muss neu geprüft werden.
3. **Alltag → Einkaufsliste.** „Brot, Milch“ tippen oder lokal diktieren. Brot abhaken, offene Artikel anhören und die Änderung zurücknehmen. Eine Beispielfrage wird erst beim Vorlesen laut.
4. **Zeitpläne.** Eine lokale Erinnerung für die Zukunft anlegen. iOS entscheidet über die Zustellung. Ein Reisehinweis prüft weder Fahrzeug noch Haltestelle. Reise beenden entfernt zugehörige Hinweise, die übrigen bleiben erhalten.

## Bauen und prüfen

Geprüft mit Xcode 27.3. Das Projekt ist eingecheckt. Vor dem ersten Öffnen im Ordner ios mit `bash setup-weltgraph.sh` das Swift-Paket der [Weltgraph DB](https://github.com/moinsen-dev/weltgraph-db/tree/9e698708c8bc91bbeaba8db41bfed530f38da3c4) vorbereiten. Benötigt werden Zugriff auf dieses Repository, ein Apple-Silicon-Mac, Xcode und für den Neubau rustup mit den Targets aarch64-apple-darwin, aarch64-apple-ios und aarch64-apple-ios-sim. Alternativ nimmt das Skript einen absoluten Pfad zu einem Checkout der festgelegten Revision mit gebautem Swift-Paket an. Die Build-Artefakte bleiben außerhalb von Git. Nach Änderungen an project.yml im Ordner ios mit `xcodegen generate` regenerieren. Xcode löst beim ersten Build [WebRTC](https://github.com/stasel/WebRTC) 159.0.0 auf. Für echte Geräte das eigene Entwicklungsteam in Xcode auswählen.

```sh
cd ios
bash setup-weltgraph.sh
xcodebuild -project Percepta.xcodeproj -scheme Percepta \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO test
cd LiveServer
npm ci
npm test
```

Die UI-Tests verwenden ausschließlich im Debug-Build eine eigene temporäre Weltgraph-Datei. Die Tests des Servers laufen mit Node 22.23.1, SQLite, lokalem HTTP und einem simulierten Anbieter. Sie brauchen keine Zugangsdaten.

## Was das Gerät verlässt

- Reise, Notizen, Liste und Einstellungen liegen in einer lokalen Weltgraph-Datenbank mit iOS-Dateischutz und Backup-Ausschluss. Beim ersten Start prüft Percepta das alte Journal, weist Ortskennungen zu und ersetzt es erst nach einem vollständigen Lesevergleich. Der bestehende Dateiname percepta.json bleibt aus Gründen der atomaren Umstellung erhalten. Der Inhalt ist eine Weltgraph-Datenbank. Jeder Speichervorgang erstellt aus dem aktuellen Zustand einen neuen Graphen im Arbeitsspeicher, überprüft die exportierte Datei und ersetzt den bisherigen Bestand. Das entfernt auch veraltete Suchdaten. Der Aufwand wächst mit der Zahl der Einträge. Sehr große Bestände wurden nicht vermessen.
- Vision verarbeitet Einzelbilder lokal. Die App speichert die Aufnahme nicht in der Datenbank. Beim Auswählen eines bestehenden Fotos kann iOS das Original aus iCloud beziehen. Das Diktat verlangt lokale Spracherkennung. Ohne installiertes Sprachmodell bleibt die Tastatur. Bildfragen benötigen ein verfügbares bildfähiges Apple-Modell ab iOS 27.
- Die Adressabfrage verwendet auf Wunsch Apple-Dienste. Die Übergabe an Karten enthält das Ziel. Es gibt keinen automatischen Fahrplanabruf. Erinnerungen sind lokale Mitteilungen mit neutraler Vorschau.
- Der öffentliche Quellstand enthält keine Serveradresse. Eine Testinstallation kann einen privaten Zugang enthalten. Wer ein Zeitkonto prüft, sendet den Zugangscode an den eingegebenen Betreiber. Nur dessen vertrauenswürdige HTTPS-Adresse verwenden. Nach Zustimmung wird Ton und ausschließlich bei gewählter Kamera ein neues Bildsignal über WebRTC an OpenAI übertragen. Der Dialog wertet Eingabetranskripte von Live für Stopp und Rückkehr zur lokalen Bedienung aus. Der Server vermittelt die Sitzung. Bilder aus der Leseansicht und persönliche Erinnerungen gehören nicht zum Aufruf.

## Optionaler Testserver für ein Zeitkonto

`LiveServer/server.js` bindet an 127.0.0.1, Port 8092. Ein Betreiber stellt für einen Gerätetest einen abgesicherten HTTPS-Zugang bereit. Ein Prozess mit eigener Datenbank entspricht einem gemeinsamen Konto. Keine Mandantenverwaltung. Keine privaten Schlüssel in App oder Git.

Die Laufzeitumgebung stellt `OPENAI_API_KEY`, einen unabhängigen zufälligen `PERCEPTA_PASS` mit mindestens 24 Zeichen, das Gesamtbudget `PERCEPTA_SECONDS` und einen dauerhaften Pfad `PERCEPTA_DATABASE` außerhalb des Projekts bereit. Start im Ordner LiveServer mit `npm start`. Nur der Betreiber hält den API-Schlüssel. Ein echter Aufruf kann Gebühren verursachen.

Für eine private Geräteinstallation kann statt des Zugangscodes die Umgebungsvariable `PERCEPTA_TAILNET_OWNER` den vom lokalen Tailscale-Serve-Proxy bestätigten Anmeldenamen festlegen. Diese Variante setzt einen vertrauenswürdigen Rechner und einen exklusiven lokalen Proxy voraus, der eingehende Identitätsheader selbst setzt. Keine öffentliche Weiterleitung. Den Ursprung als private HTTPS-Adresse mit Endung .ts.net in `Percepta/Configuration/PrivateEndpoint.txt` hinterlegen und neu bauen. Diese Datei ist lokal und enthält keine Schlüssel. Das iPhone benötigt Zugang zum selben privaten Netz und zum laufenden Vermittler. Ein Ausfall deaktiviert nur Live.

GET /balance meldet verbleibende Sekunden und offene Abrechnung. POST /start reserviert vor dem Verbindungsaufbau. POST /stop fordert das Ende an. Der Server begrenzt die Laufzeit zusätzlich. Erst der Endbeleg gibt nicht genutzte Sekunden frei. Fehlt er, bleibt das Konto bis zur Klärung gesperrt. Die Reservierung begrenzt die Kontobelastung. Eine abweichende Anbieterrechnung ist separat zu prüfen. Keine automatische Nachzahlung oder erneute Verbindung.

Technische Referenzen vom 19. Dezember 2026 sind die [Live-Sitzung](https://developers.openai.com/api/reference/resources/live/methods/create/) und [Live-Ereignisse](https://developers.openai.com/api/docs/guides/live-conversations).

## Persönliches Wissen ab Build 2

**Orte und Notizen** führt zu den gespeicherten Angaben. Ort und Zusatz bezeichnen zum Beispiel „Gemeindehaus“ und „Nord“. Beim späteren Besuch lässt sich der Eintrag unter „Unterwegs“ auswählen. Die Einkaufsliste hat eine eigene Ortsauswahl. Wer dort einen Ort auswählt, ändert sein Reiseziel dadurch nicht.

1. Über „Neue Erinnerung“ eine Quelle, einen Bezug und die Aussage eintragen. Angaben anderer und von Veranstaltern brauchen einen Absender und ein Ende. Sie sind lokal erfasste öffentliche Informationen. Percepta lädt sie weder automatisch herunter noch veröffentlicht sie.
2. Unter „Vorliebe“ lässt sich die Ausgabe beim Einkauf einstellen. Freitext wird als Wissen angezeigt. Nur die angebotenen Einstellungen verändern die App automatisch. Bei widersprüchlichen Einstellungen bleibt die Standardausgabe aktiv. Die Übersteuerung endet beim Verlassen des Einkaufs.
3. „Nur heute“ endet um Mitternacht gemäß Systemkalender zur Eingabezeit. „Bis zum Umbau“ verlangt einen Prüftermin. Bis dahin kann die Person jederzeit korrigieren. Am Termin verfällt der Eintrag. Es gibt keine automatische Baustellenerkennung. „Immer an diesem Ort“ gilt bis zur Änderung oder Löschung.
4. Über „Woher weißt du das?“ die Quelle hören. „Was weißt du über diesen Ort?“ trennt persönliche und öffentliche Angaben. Beim Zurückziehen wird der lokale Eintrag gelöscht. Eine Meldung lässt sich über das Systemmenü an einen selbst gewählten Empfänger teilen. Percepta betreibt keinen zentralen Meldedienst.
5. „Vergiss diesen Ort“ zeigt die betroffenen Daten vor der Löschung. Eine laufende Reise dorthin endet mit ihren zugeordneten Hinweisen. Der Kaufzettel und unabhängige Zeitpläne bleiben erhalten.

### Gerätewechsel

Auswahl und Vorschau sind lokal. Das alte iPhone erstellt eine mit [CryptoKit](https://developer.apple.com/documentation/cryptokit/aes/gcm) verschlüsselte Datei mit eigenem zufälligem Schlüssel. Schlüssel getrennt sichern, bevor die Ansicht geschlossen wird. Die Kopierfunktion begrenzt die Zwischenablage auf das Gerät und 90 Sekunden. Die Datei enthält ausschließlich ausgewählte gültige Angaben einschließlich ihrer Herkunft und Ortskennung. Keine vollständige Datenbanksicherung. Auf dem neuen Gerät Datei und Schlüssel zusammenführen, Angaben prüfen und ausdrücklich übernehmen. Bei Konflikten bleibt der Bestand unverändert. Exportierte Kopien und an andere geteilte Meldungen lassen sich nicht durch lokales Löschen zurückholen.
