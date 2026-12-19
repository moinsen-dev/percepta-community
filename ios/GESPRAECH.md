# Percepta im Gespräch · Build 4 vom 19. Dezember 2026

Build 3 hielt lokale Aufträge und Livegespräche getrennt, damit keine persönlichen Einträge in ein Gespräch gelangen. Damit konnte GPT Live selbst keine App-Aufträge ausführen. In Build 4 spricht der Mensch durchgehend mit GPT Live 1.2. Das iPhone entscheidet, welche Daten es für den jeweiligen Auftrag bereitstellt und welche Änderungen es ausführt.

## Selbst ausprobieren

1. „Siri, sprich mit Percepta“ oder in Percepta einmal mit zwei Fingern tippen. Mit VoiceOver gilt der Zweifinger-Doppeltipp. Alternativ „Mit Percepta sprechen“ wählen.
2. Beim ersten Mal den Hinweis anhören und die Geste zum Zustimmen wiederholen. Die Freigabe gilt bis zum Widerruf. iOS fragt separat nach dem Mikrofon.
3. „Merk dir für den Sonnenmarkt, dass der Eingang links neben der Bäckerei ist. Das gilt dauerhaft.“ Die Rückfrage prüfen, dann „Ja, bitte speichern“ oder „Nein“ sagen.
4. „Setz noch Milch und zwei Äpfel auf die Einkaufsliste.“ Im nächsten Gespräch „Was weißt du noch über den Eingang beim Sonnenmarkt?“ fragen. „Woher weißt du das?“ bezieht sich auf einen eindeutig ausgewählten Eintrag.
5. „Kamera aus“ beendet die Bildübertragung. „Stopp“ oder die Geste beendet das Gespräch. Bei Netzproblemen die Geste verwenden. Das Reiseende ist ein eigener Auftrag.

Das Testkonto begrenzt jedes Gespräch auf höchstens zwei Minuten. Die private Installation braucht den laufenden Vermittler und das private Netz. Ohne Verbindung bleiben die örtlichen Ansichten, Formulardiktat und Vorlesen verfügbar. Startansage, Fehlerhinweise und manuelles Vorlesen können andere Stimmen verwenden.

## Was bei einem Auftrag passiert

- [WebRTC](https://developers.openai.com/api/docs/guides/voice-webrtc?api=live) überträgt den Ton an OpenAI. Die Kamera startet ausgeschaltet. Erst eine bestätigte Anfrage schaltet sie zu. Für das lokale Lesen im Gespräch fragt die App gesondert nach der Weitergabe des erkannten Texts. Private Post in der lokalen Leseansicht öffnen.
- Bei einer [Delegation](https://developers.openai.com/api/docs/guides/live-delegation?delegation-mode=client) verarbeitet der private Vermittler den transkribierten Auftrag (bis 1.000 Zeichen), bis zu 300 Zeichen des vorigen Auftrags und die Information, ob eine Bestätigung aussteht. GPT-5.4-mini schlägt bis zu fünf Aktionen aus [der erlaubten Liste](LiveServer/tools.js) vor. Es hat keine Stimme und erhält keinen direkten Datenbankzugriff. Die Aufrufe verwenden store=false.
- [Das iPhone](Percepta/Actions.swift) prüft den Auftrag. Es kann Orte, Wissen, Quellen und Vorlieben abfragen oder ändern, Reisen und Einkauf bearbeiten, Zeitpläne verwalten, Standort und Karten anfordern, lesen, Kamera, Einstellungen und Zeitkonto bedienen sowie Ansichten öffnen. Die Weltgraph-Datei bleibt auf dem Gerät. Angefragte Ergebnisse wie Ortsnamen, Hinweise oder Einkaufslisten können im Klartext an GPT Live gehen.
- Für sensible Aktionen wie das Speichern einer Ortsnotiz, Löschen eines Orts oder die Kamera ist eine weitere eindeutige Antwort innerhalb von 35 Sekunden nötig. Eine Änderung der Datenbank erkennt die App an der erfolgreichen Speicherung. Sie meldet das Ergebnis an GPT Live zurück. Eine zusätzliche Prüfung auf voreilige gesprochene Erfolgsmeldungen erkennt typische Formulierungen. Irrtümer des Modells bleiben möglich.
- Systemfreigaben, Dateiauswahl, Schlüssel und Gerätewechsel bleiben unter Kontrolle des Menschen. Karten ist eine externe App. Keine Freigabe zum Überqueren von Straßen, zur Fahrzeugwahl oder zur selbständigen Navigation.

## Abnahme der Testfassung

| Prüfung | Beobachtung |
| --- | --- |
| Echtes Livegespräch auf dem iPhone mit eingespeister künstlicher deutscher Sprache | Nach Rückfrage und Zustimmung wurde die Ortsnotiz geschrieben. Im selben Gespräch kamen zwei Einkaufspositionen hinzu. Eine neue Instanz öffnete dieselbe Weltgraph-Datei und prüfte beide Ergebnisse. |
| Separates Livegespräch mit unabhängig vorbereiteter Testdatenbank | Nach einer zunächst unnötigen Rückfrage wurde die Ortszuordnung überarbeitet. Im Wiederholungstest enthielt das Antworttranskript „links neben der Bäckerei“. Kein Nachweis eines durchgehenden Neustarts zwischen den beiden Gesprächen. |
| Rückmeldung | Im Versuch setzte die Antwort zu früh ein. Die App fordert während der Delegation Stille an und prüft Änderungen über die Speicherrevision. Der zusätzliche Revisionstest lief nach dem kostenpflichtigen Versuch. |
| Automatische Tests | 24 Kernprüfungen auf dem iPhone und im Simulator, zehn verschiedene Oberflächenfälle über mehrere Läufe und sieben Servertests bestanden. Die Oberflächentests simulieren die Verbindung. Reguläre Tests verbrauchen kein Liveguthaben. |
| Freigabe | Signierte Testinstallation. Mikrofon, Lautsprecher, Siri, Kamerabild, VoiceOver und vollständige Alltagstage mit blinden Menschen bleiben praktisch zu prüfen. Die Geräteversuche belegen ausgewählte Aufträge. |

## Oberflächenprüfung

Beim ersten Durchgang fehlten eindeutige Hinweise auf Mikrofon, Widerruf und die Geste mit VoiceOver. Die Systemeinstellungen zur lokalen Sprachausgabe konnten als zweiter Gesprächsmodus erscheinen. Die aktualisierte Fassung zeigt den Mikrofonstatus bei verbundener Sitzung, erklärt den Widerruf und führt zur Live-Stimmenwahl. Die separate Systemstimmprobe entfällt. Der große Zustimmungsbutton ist bei sehr großer Schrift nach Scrollen erreichbar, Abbrechen bleibt am unteren Rand. Die Geste funktioniert unabhängig von der Position des Buttons. Die langen deutschen Wörter umbrechen bei großer Schrift teilweise mit Trennstrich. Die volle Schriftgröße bleibt erhalten. Der Startbildschirm fragt das Guthaben erst auf Anforderung ab. Im simulierten Gespräch gibt es keinen echten Mikrofonstatus und keine laufende Uhr.

## Grenzen des Testkontos

Ein gemeinsames Zeitkonto reserviert vor dem Start. Zusätzlich begrenzt PERCEPTA_TOOL_LIMIT die Gesamtzahl der Modellaufrufe je Kontodatenbank. Ohne Einstellung sind sie gesperrt. Die Testkonfiguration erlaubt 80 Versuche, zählt auch fehlgeschlagene Anfragen und begrenzt den Anfragekörper auf 8.000 Byte sowie die Ausgabe auf 400 Token. Bei konservativ angesetzten 12.000 Eingabetoken und 400 Ausgabetoken pro Versuch ergeben sich mit den [Modellpreisen](https://developers.openai.com/api/docs/models/gpt-5.4-mini) von 0,75 und 4,50 USD je Million Token rund 0,86 USD für 80 Versuche. Das ist eine Kalkulation. Die Abrechnung des Anbieters wurde nicht geprüft. Livezeit wird separat gezählt.
