# Percepta auf dem iPhone · Sprachabnahme am 19. Dezember 2026

Historischer Bericht. Für die aktuelle Sprachbedienung gilt [Build 4](GESPRAECH.md).

**Build 3 ist ein Geräteversuch. Die Produktabnahme bleibt offen.** In Build 2 waren Formulardiktat, Vorlesetasten und eine separat einzurichtende WebRTC-Verbindung implementiert. Die Startseite blieb stumm. Die Hörprobe verwendete die Systemstimme. Die App konnte einen gesprochenen Auftrag nicht über mehrere Antworten hinweg verfolgen. Die vorigen Tests hatten diese Lücke übersehen.

## Ohne Blick auf das Display

1. „Siri, sprich mit Percepta“ startet den Kurzbefehl. In der App einmal mit zwei Fingern tippen, mit VoiceOver zweimal. Die akustische Begrüßung erklärt die Geste. Erst ein bewusster Start aktiviert den Dialog. iOS fragt beim ersten Gebrauch nach Berechtigungen. Die App kann diese nicht selbst erteilen.
2. Nach dem Signal sprechen und eine kurze Pause lassen. „Hilfe“, „Hilfe unterwegs“, „Hilfe Lesen“, „Hilfe Einkauf“, „Hilfe Notizen“, „Hilfe Live“ und „Einstellungen“ erklären die Befehle. „Wiederholen“, „Quelle“, „abbrechen“, „langsamer“ und „Stopp“ funktionieren im lokalen Dialog. „Ruhe“ beendet ihn ohne Reisepause.
3. „Ziel Hauptbahnhof“, „Eingang West“, „Linie 8“, „Richtung Ost“, „Punkt Aufzug“, „Reiseplan“, „Pause“, „Fortsetzen“. „Wo bin ich“ fragt die Adresse ab. „Navigation“ verlangt vor der Übergabe an Karten ein Ja. „Ausstieg um 10 Uhr 15“ ist eine Zeitangabe. „Anzeige vergleichen“ liest ein neues Bild getrennt vom Plan.
4. „Merk dir Klingel links“, „nur heute“, „Ortswissen“, „Angabe 1“, „Quelle“, „korrigieren“, „Klingel rechts“, „vergiss das“, „ja“. Ein Ort mit mehreren Zusätzen erfordert Auswahl. Die Daten bleiben in der eingebetteten Weltgraph DB.
5. „Einkaufsliste“, „Brot und Milch“, „ersetze Milch durch Haferdrink“, „hab ich“, „rückgängig“. „Lesebeispiel“, „Summe“, „Zeile 1“, „ganze Seite“, „Seiten löschen“ nutzt echte lokale Texterkennung auf einer Testkarte. „Brief lesen“, „nächste Seite“, „vorherige Seite“, „finde Fälligkeit“, „Foto wiederholen“ nutzt die Rückkamera. Die Spracheingabe kennt feste Ausdrücke. Texttreffer bei Datum, Betrag und Allergenen können fehlen oder falsch zugeordnet sein.
6. „Hörprobe“ spielt die aufgezeichnete GPT-Live-Begrüßung ab. „Livegespräch“ bietet Ton an, „Livehilfe“ zusätzlich die Kamera. Standard ist eine Minute. Auch 15, 30 und 120 Sekunden sind wählbar. Erst „Live starten“ gibt die genannte Übertragung frei. „Live beenden“ oder die Geste stoppt. „Percepta lokal“ wechselt zurück. Das gesprochene Ende benötigt ein empfangenes Eingabetranskript. Die Geste beendet die Verbindung direkt am Gerät.

Der Live-Dienst bekommt keine gespeicherten Angaben. Er darf keine lokalen Änderungen vornehmen. Spracheingaben im laufenden Gespräch erreichen OpenAI. Die festen lokalen Hinweise sind synthetische Sprachaufnahmen mit Qwen3-TTS. Für frei formulierte lokale Antworten und vertrauliche Lesetexte nutzt die App weiterhin die beste verfügbare deutsche iOS-Stimme. Sprachbefehle setzen ein verfügbares deutsches Offline-Sprachmodell voraus. Freie Konversation läuft über GPT Live. Die getrennten Stimmen bleiben hörbar.

## Abgleich mit PRD 2.0 und Bauentscheidung

Die Bauentscheidung begrenzt das Versprechen des PRD. Die 36 Bedarfe sind hier nach Funktionen zusammengefasst. Eine Umsetzung im Code ist kein Beleg für selbstständige Benutzung.

| Kapitel | Nachweis in der App | Offene Grenze |
|---|---|---|
| 1–3 Aufgaben, Nutzergruppen, zusammenhängende Begleitung | Gesprochene und sichtbare Einstiege verwenden denselben Reise-, Listen- und Ortsbestand. | Wechsel zwischen Aufgaben mit beiden Personengruppen prüfen. |
| 4 Bedienung | Begrüßung, Kurzbefehl, Zwei-Finger-Geste, lokale Folgefragen, Ton und Haptik, Stopp, erneute Freigabe nach Verlust des Audiogeräts. | Systemdialoge, Übertragung zwischen Geräten und erweiterte Formulare erfordern weiter Systembedienung. Kein freies Sprachverständnis für jede App-Funktion. |
| 5 Mobilität | Ziel, Adresse mit Hausnummer soweit vorhanden, Kartenübergabe, Orientierungspunkt mit Zeit, Aushang, Etage, Rückziel und zeitliche Hinweise. | Keine zuverlässige Kreuzungs-, Ampel- oder Haltestellendatenbank, keine laufende Wegkorrektur, keine automatische Richtungsbestätigung, keine Echtzeitabfahrten. |
| 5 Alltag | Liste, kurze Antworten, OCR für Einzelbilder, lokale Seitenfolge, Teilfragen, Termin mit Bestätigung und vorbereitete Frage. | Keine Garantie für Preisschildzuordnung, Fristen, Rechnungssumme oder Allergenfreiheit. Bildbeschreibung braucht ein verfügbares lokales Bildmodell. |
| 6 Wissen | [Weltgraph-Abnahme](GEDAECHTNIS.md), zusätzliche Dialogtests für Speichern, Quelle, Korrektur und Vergessen. | Gerätewechsel mit zwei realen Geräten offen. |
| 7 Wahrnehmung | Freihändige Auslösung, lokale Aufnahme, separate WebRTC-Ton- und Videositzungen, ausdrückliche Freigabe. | Ausrichtung, Gegenlicht, Bewegung und Ausgabe über verschiedene Kopfhörer offen. Keine Brillen- oder LiDAR-Pflicht. |
| 8–9 Zugang und Finanzierung | Lokale Hinweise mit Herkunft. Gemeinsames begrenztes Testkonto mit Reservierung, Rückgabe und Sperre bei fehlendem Endbeleg. | Kein gemeinsamer Meldedienst, Sponsorportal oder Kassenvertrag. Anbieterrechnung separat abgleichen. |
| 10 Vertrauen | Keine automatische Medienübertragung beim Start. Stopp bei Hintergrund und Audioverlust. Keine dauerhafte Ablage der lokalen Leseseiten. | Abbruch bei echtem Funkloch und versehentliche Bildinhalte in Livevideo offen. |
| 11–13 Qualität, Entscheidungen, Wünsche | Testbelege und Umfang unten. | Unabhängige Tagesabnahme ohne Sicht ausstehend. |

### Umfang der 36 Bedarfe

- **12 Kernaufgaben** betreffen VoiceOver mit wählbarer Ausgabe, Produktmerkmale, ruhigen Einkauf, Speisekarte, Sprachtempo, Rechnung, Post, lokale Erinnerungen, große Bedienelemente, direkten Einstieg, unmittelbare Rückmeldung und verständliche Fehler. Die Funktionen sind zugänglich gemacht. Die Vollständigkeit jeder Rückmeldung und die praktische Verständlichkeit sind offen.
- **16 begrenzte Aufgaben** betreffen relative Zielrichtung, kartierte Ampel, Fahrzeuganzeige, Eingang, Gebäudeübersicht, Etage, Innenraumhinweise, räumliche Straßeneinordnung, Navigation, Neuorientierung, Regal und Liste, Preis, Allergene, Farbe, Objektlage und Offlinebetrieb. Eine eigene räumliche Kartenauswertung für Zielrichtung, Kreuzungen, Haltestellen und Ampeln fehlt. Im Gebäude helfen nur vorliegende Texte, eigene Hinweise und Nachfragen.
- **8 ausdrückliche Ausnahmen** umfassen zwei Anforderungen zur Hinderniswarnung sowie Stufenhöhe, Fahrzeugtür, freien Sitzplatz, Rolltreppenrichtung, Mitteilung ans Fahrpersonal und Smart Home. Keine Freigabe zum Gehen, Queren oder Einsteigen.

## Prüfnachweise

- Echte [GPT-Live-1.2-Sitzungen](https://developers.openai.com/api/docs/models/gpt-live-1.2) über den privaten Testzugang. WebRTC am Mac lieferte deutsche Sprache und erkannte das Wort „Sonnentor“ auf einem synthetischen Schild nach einer künstlichen Sprachfrage.
- Auf dem iPhone 16 Pro Max blieb beim ersten Test ohne Audiofluss die Antwort aus, obwohl die Verbindung stand. Im zweiten Lauf ersetzte ein Test-Audiogerät Mikrofon und Lautsprecher. Die native App erhielt auf eine kontinuierliche stumme Tonspur deutsche Antwortfragmente und Audiosamples mit Signal. Kein echter Raumton, keine Kamera des Telefons. Die kostenpflichtige Probe läuft nicht in der regulären Testsuite.
- Die vier Tests belasteten das Zeitkonto zusammen mit 70 von 600 Sekunden. Der letzte Abruf ergab 530 Sekunden ohne offene Reservierung. Das ist der Stand des Testkontos, kein Rechnungsbeleg.
- Der lokale Dialogtest übergibt erkannte Texte direkt an die Befehlsverarbeitung. Der UI-Test unterdrückt die Mikrofonaufnahme. Weder Test belegt reale Spracherkennung bei Umgebungslärm.

**Freigabe bleibt gesperrt.** Mit abgedecktem Display beide Tage einschließlich Kaltstart, Systemrechten, Kopfhörerverlust, Unterbrechung, Ortswechsel, Funkloch und echtem gesprochenem Stopp prüfen. Keine Bedienhilfe durch eine sehende Person voraussetzen. Unerwartete Übertragung, nicht hörbarer Zustandswechsel, eine falsche Richtungsbestätigung oder eine unbemerkte Belastung verhindern die Abnahme.

## Oberflächenprüfung

In der getrennten Sichtprüfung der 19 Aufnahmen waren der Zeitpunkt zum Sprechen, der Unterschied zwischen Zugang und Kostenfreigabe sowie „Startansage aus“ missverständlich. Der Reiseplatzhalter war bei großer Schrift abgeschnitten. Korrigiert wurden Sprechhinweis, Gestenbeschreibung, Beschriftungen, positiver Schalter, feste Feldtitel, Vorrang des Sprachstarts und Position der Livehilfe. Eine wiederholte Reiseprüfung zeigte zusätzlich einen versetzten Bildausschnitt nach dem Speichern. Die Ansicht springt beim Wechsel zwischen Eingabe und Plan jetzt an den Anfang.

Die ursprüngliche Gestenprüfung scheiterte beim Berechnen der Berührungspositionen über dem gesamten Fenster und später über der beschrifteten Taste. Der Test setzt beide Finger auf gewöhnliche Textflächen. Damit prüft er, ob Einstieg und Ende ohne Suche nach der Taste möglich sind. VoiceOver verwendet eine eigene Aktion mit Doppeltipp, deren Erreichbarkeit auf dem Gerät separat zu prüfen ist.

Offen bleiben insbesondere die Verständlichkeit der Systemdialoge, der Kontrast der Systemplatzhalter und die Eindeutigkeit von „Erinnerung“ für Termin und Ortswissen. Eine Sichtprüfung kann weder die Sprachpausen noch die Unterscheidbarkeit zwischen aktivem Mikrofon und Verarbeitung nachweisen.

Im Simulator bestanden sieben von acht Oberflächenfällen im hellen Lauf. Nach Korrektur der Scrollposition bestanden der Reiseablauf mit sichtbarem Ziel und drei weitere Fälle im dunklen Lauf. Damit ist jeder der acht Fälle mindestens einmal erfolgreich gelaufen. Die dunkle Aufnahme zeigte zusätzlich einen zu schwachen Kontrast der Haupttaste. Die Beschriftung wechselt jetzt mit dem Farbschema und die Stopptaste erhält ein dunkleres Rot. Für die Schlussprüfung wurden die betroffenen Ansichten mit großer Schrift und Sprachmodus erneut ausgewählt.

Der letzte Simulatorlauf bestand alle 21 Kerntests und die beiden wiederholten Oberflächenfälle für große Schrift und Sprache. Die Aufnahmen zeigen dunkle Schrift auf der hellen Sprechtaste und weiße Schrift auf der dunkelroten Stopptaste. Die signierte App wurde erneut installiert und im Gerätebestand bestätigt.
