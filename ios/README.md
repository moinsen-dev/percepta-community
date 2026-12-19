# Percepta auf dem iPhone

Deutsche Testfassung für iPhone ab iOS 18. Die App startet ohne Anmeldung. [Prüfstand und Einsatzgrenzen](ABNAHME.md) gelten auch für signierte Builds. Die App gibt keine Verkehrssituation frei.

## Direkt ausprobieren

1. **Vorlesen → Beispielkarte lesen.** Das iPhone erzeugt ein Bild mit einer Speisekarte und liest es mit Vision. Eine Zeile antippen oder den ganzen Text hören. „Bild und Ergebnis verwerfen“ entfernt die aktuelle Ansicht.
2. **Unterwegs.** Als Ziel „Markt Nord“ eintragen. In „Orte und Notizen“ einen befristeten Hinweis für dieses Ziel anlegen. Reise pausieren, App schließen und wieder öffnen. Beim Wechsel zu „Markt Süd“ darf der Hinweis nicht mehr erscheinen. Nur eigene bestätigte Punkte gelten als Erinnerung. Die aktuelle Position muss neu geprüft werden.
3. **Alltag → Einkaufsliste.** „Brot, Milch“ tippen oder lokal diktieren. Brot abhaken, offene Artikel anhören und die Änderung zurücknehmen. Eine Beispielfrage wird erst beim Vorlesen laut.
4. **Zeitpläne.** Eine lokale Erinnerung für die Zukunft anlegen. iOS entscheidet über die Zustellung. Ein Reisehinweis prüft weder Fahrzeug noch Haltestelle. Reise beenden entfernt zugehörige Hinweise, die übrigen bleiben erhalten.

## Bauen und prüfen

Geprüft mit Xcode 27.3. Das Projekt ist eingecheckt. Nach Änderungen an project.yml im Ordner ios mit `xcodegen generate` regenerieren. Xcode löst beim ersten Build [WebRTC](https://github.com/stasel/WebRTC) 159.0.0 auf. Für echte Geräte das eigene Entwicklungsteam in Xcode auswählen.

```sh
cd ios
xcodebuild -project Percepta.xcodeproj -scheme Percepta \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO test
cd LiveServer
npm ci
npm test
```

Die UI-Tests verwenden ausschließlich im Debug-Build ein eigenes temporäres Journal. Die Tests des Servers laufen mit Node 22.23.1, SQLite, lokalem HTTP und einem simulierten Anbieter. Sie brauchen keine Zugangsdaten.

## Was das Gerät verlässt

- Reise, Notizen, Liste und Einstellungen liegen in einer geschützten JSON-Datei mit Backup-Ausschluss. Nach Löschen der App gibt es keine Wiederherstellung über Percepta. Einträge sind dem Zielnamen exakt zugeordnet. Gleichnamige Orte brauchen einen unterscheidbaren Zusatz. Abgelaufene Hinweise werden ausgefiltert und beim Öffnen oder Aktivieren bereinigt.
- Vision verarbeitet Einzelbilder lokal. Die App speichert die Aufnahme nicht im Journal. Beim Auswählen eines bestehenden Fotos kann iOS das Original aus iCloud beziehen. Das Diktat verlangt lokale Spracherkennung. Ohne installiertes Sprachmodell bleibt die Tastatur. Bildfragen benötigen ein verfügbares bildfähiges Apple-Modell ab iOS 27.
- Die Adressabfrage verwendet auf Wunsch Apple-Dienste. Die Übergabe an Karten enthält das Ziel. Es gibt keinen automatischen Fahrplanabruf. Erinnerungen sind lokale Mitteilungen mit neutraler Vorschau.
- Die optionale Livehilfe hat keinen voreingestellten Server. Wer ein Zeitkonto prüft, sendet den Zugangscode an den eingegebenen Betreiber. Nur dessen vertrauenswürdige HTTPS-Adresse verwenden. Nach Zustimmung wird ein neues Bild- und Tonsignal über WebRTC an OpenAI übertragen. Der Server vermittelt die Sitzung. Bilder aus der Leseansicht und das Journal gehören nicht zum Aufruf.

## Optionaler Testserver für ein Zeitkonto

`LiveServer/server.js` bindet an 127.0.0.1, Port 8092. Ein Betreiber stellt für einen Gerätetest einen abgesicherten HTTPS-Zugang bereit. Ein Prozess mit eigener Datenbank entspricht einem gemeinsamen Konto. Keine Mandantenverwaltung. Keine privaten Schlüssel in App oder Git.

Die Laufzeitumgebung stellt `OPENAI_API_KEY`, einen unabhängigen zufälligen `PERCEPTA_PASS` mit mindestens 24 Zeichen, das Gesamtbudget `PERCEPTA_SECONDS` und einen dauerhaften Pfad `PERCEPTA_DATABASE` außerhalb des Projekts bereit. Start im Ordner LiveServer mit `npm start`. Nur der Betreiber hält den API-Schlüssel. Ein echter Aufruf kann Gebühren verursachen.

GET /balance meldet verbleibende Sekunden und offene Abrechnung. POST /start reserviert vor dem Verbindungsaufbau. POST /stop fordert das Ende an. Der Server begrenzt die Laufzeit zusätzlich. Erst der Endbeleg gibt nicht genutzte Sekunden frei. Fehlt er, bleibt das Konto bis zur Klärung gesperrt. Die Reservierung begrenzt die Kontobelastung. Eine abweichende Anbieterrechnung ist separat zu prüfen. Keine automatische Nachzahlung oder erneute Verbindung.

Technische Referenzen vom 19. Dezember 2026 sind die [Live-Sitzung](https://developers.openai.com/api/reference/resources/live/methods/create/) und [Live-Ereignisse](https://developers.openai.com/api/docs/guides/live-conversations).
