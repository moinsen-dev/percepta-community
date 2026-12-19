# Persönliches Wissen · Prüfung für Build 2

Stand 19. Dezember 2026. Abnahme für den lokalen Umfang aus Kapitel 6. Die [übergreifenden Kriterien](ABNAHME.md) für VoiceOver, Mobilität und Livebetrieb bleiben eigenständig.

## Was als erfüllt zählt

| Fall | Umsetzung | Überprüfung |
|---|---|---|
| Keine automatische Dauererinnerung | Der aktuelle Reiseauftrag bleibt bis zum Beenden wiederaufnehmbar. Danach gibt es höchstens einen optionalen Entwurf für den letzten bestätigten Orientierungspunkt. Ohne Speichern bleibt er flüchtig. | Reiseende, Neustart ohne Annahme und fehlende Übernahme in die Notizen geprüft. |
| Ort, Herkunft, Zeitpunkt und Gültigkeit | Jede Angabe hat eine UUID als Quellschlüssel, einen Fakt und eine Beziehung vom Ort zur Erinnerung. Die Quelle enthält die fachlichen Metadaten. Die Zuordnung zu persönlicher oder öffentlicher Information ergibt sich aus der Quellenart. Zugriff und Veröffentlichung bleiben lokal unter Kontrolle der Person. | Migration zweier früherer Angaben, Lesen über die Swift-Schnittstelle der DB, Faktenzahl, Kanten und Einkauf geprüft. |
| Vorliebe und Übersteuerung | Einkauf verwendet den gewählten Ort oder das aktive Reiseziel. Bei Pause fällt das Reiseziel weg. Nur eine eindeutige Vorgabe steuert die Ausgabe. Die Wahl eines anderen Ladens ändert die Reise nicht. | Vorliebe, Übersteuerung, Pause, anderer Ort und Neustart geprüft. Freitext wird nicht als ausführbare Anweisung benutzt. |
| Eigene Erfahrung | Angabe bestätigen, berichtigen, anhören oder einzeln zurückziehen. Bei Änderung bleibt die Identität des Eintrags erhalten. Andere Besuche behalten ihre eigenen Einträge. | Korrektur mit erhaltener zweiter Besuchsnotiz, Rücknahme und Neustart geprüft. |
| Information anderer | Absender und Gültigkeit sind Pflicht. Hinweise anderer bleiben unbestätigt. Eine Meldung kann die Person selbst über das Teilen-Menü senden. | Ungültige Eingabe abgewiesen. Keine externe Meldung verschickt. Keine zentrale Veröffentlichung oder fremde Löschzusage. |
| Zeitgrenzen | „Nur heute“, Prüftermin für „Bis zum Umbau“, festes Datum, dauerhafte eigene Angabe. Prüfung beim Abruf, bei Aktivierung und über die nächste Zeitgrenze. | 30 unterschiedliche Zeitgrenzen sowie Ablauf mit leerem Wiedergabespeicher und anschließendem Neustart geprüft. |
| Aktuelles Bild | Kameraaufnahmen bleiben im Arbeitsspeicher. Bei festgestellter deutlicher Bewegung, Sensorausfall während der Messung, Bildwechsel oder Hintergrundwechsel wird die alte Ansicht verworfen. Plan und Aufnahme lassen sich im Stand getrennt anhören. | Bildvergleich ohne Übernahme in die DB geprüft. Keine Zusage, dass jeder Szenenwechsel erkannt wird. Bewegungsschwellen und tatsächliche Kameraführung im Feld offen. |
| Widerspruch und Nachfrage | Zu unterschiedlichen Angaben desselben Bezugs gibt es einen Warnhinweis. Abweichungen zwischen gespeichertem Eingang und Aussagen werden konservativ angezeigt. Die App wählt keine vermeintlich richtige Version. Die Ortsauskunft trennt eigene von öffentlichen Angaben. | 90 Angaben in zwei gleichnamigen Häusern, 30 Konflikte, wechselnde Quellen und Fristen. Die Prüfung vergleicht Inhalte, sie versteht keine beliebigen semantischen Widersprüche. |
| Vergessen | Vorschau enthält betroffene Angaben und gegebenenfalls laufende Reise samt Reisehinweisen. Nach Bestätigung wird der verbleibende Bestand neu geschrieben. Keine dauerhaften Zusammenfassungen. | Nach Neustart verbleiben 30 Angaben der anderen Filiale. Volltextsuche, Quelle, Dateiinhalte, aktive Reise und abgeleitete Vorliebe auf Rückstände geprüft. |
| Selbst kontrollierter Wechsel | Nur markierte gültige Wissenseinträge werden mit einem neuen 256-Bit-Schlüssel über CryptoKit AES-GCM übertragen. Import erst nach Entschlüsselung, Vorschau und Bestätigung. Maximal 1.000 Angaben und 8 MB je Datei. | Rücklesen, fehlende Auswahl, falscher Schlüssel, veränderte Datei und Abbruch ohne Teilimport bei doppelter ID geprüft. Vollständiger Dateiaustausch zwischen zwei physischen Geräten offen. |

## Speicher und Wiederholbarkeit

Die [Build-Anleitung](README.md) nennt die festgelegte Weltgraph-Revision und den lokalen Paketaufbau. Der App-Start liest Quellen und prüft die Ortsbeziehungen mit der Datenbankabfrage reach. Der aktive Bestand steht danach als Swift-Werte für die Oberfläche bereit. Die Zuordnung zu einem Ort verwendet die UUID. Beim Anlegen und Auswählen helfen Name und Ortszusatz. Ohne unterscheidbares Merkmal kann ein gleichlautender Altbestand nicht nachträglich in mehrere Orte aufgeteilt werden.

Der Dateitausch erfolgt erst nach Rücklesen und Vergleich. Ein unlesbarer Bestand wird gegen Überschreiben gesperrt. Die Datei enthält geschützte lokale Daten. Bereits exportierte Kopien haben eine eigene Lebensdauer. Die Livehilfe erhält weder die Datenbank noch automatisch ausgewählte persönliche Aussagen.

## Fehler während der Prüfung

- Beim ersten Lauf fehlten in der neuen Datenbank die Definitionen der beiden Objekttypen und der Beziehung. Die App registriert sie vor dem ersten Datensatz.
- Die frühere Testannahme für entfernte Quellen war falsch. Die DB meldet eine unbekannte Quelle als Fehler. Der Test verlangt genau diesen Fehler und kontrolliert zusätzlich den Suchindex.
- Der Test für große Schrift erreichte zunächst die Löschvorschau nicht. Die Navigation zur Prüfung steht jetzt vor der langen Liste, die Ansageleiste schließt beim Verlassen der Detailansicht und der Test scrollt zu erreichbaren Schaltflächen.
- Bei der Sichtprüfung fehlte am Start der Ortszusatz. Adressfelder verloren nach der Eingabe ihre sichtbare Bezeichnung. Die Löschaktion verschwieg das Reiseende. Diese Punkte sind korrigiert. Der Gerätewechsel erklärt jetzt, welches iPhone den Schlüssel erzeugt. Lange Quellen und vergrößerte Schrift erfordern weiterhin Scrollen.

## Offene Produktabnahme

Für eine Freigabe müssen Personen beide Alltagsabläufe mit VoiceOver und separat mit großer Schrift auf Hardware bedienen. Zusätzlich sind echte Kamerawechsel, die Übertragung zwischen zwei Geräten, die in der Hauptabnahme genannten Zeit- und Netzgrenzen sowie die Wirkung bei Wiederbesuchen zu erheben. Ziel sind mindestens 20 Prozent weniger notwendige Rückfragen im Median bei gleicher oder besserer Erfolgsquote ohne mehr Falschaussagen. Die automatisierten Tests können diese Aussage nicht belegen.

## Verification Gate und Definition of Done

**Lokale Testfassung für Kapitel 6 bestanden. Produktfreigabe offen.** Am 19. Dezember 2026 bestanden 14 Kerntests und sieben Oberflächentests auf dem iPhone-17-Simulator. Dieselben 14 Kernfälle liefen zusätzlich auf dem iPhone 16 Pro Max. Vier getrennte lokale Servertests bestanden. Beim zusätzlichen Durchlauf des Ortsablaufs in dunkler Darstellung mit großer Schrift waren Ortsauskunft, Quellenabfrage, Wechselansicht, Löschvorschau und bestätigtes Entfernen erreichbar. Die Löschvorschau steht bewusst vor den einzelnen Detailzeilen. Erst eine zweite ausdrückliche Bestätigung entfernt Daten.

Geprüft wurde das lokale Swift-Paket aus einem bereits gebauten Checkout der festgelegten Revision. Ein vollständiger Rust-Neubau auf einem anderen Mac war nicht Teil des Nachweises. Die Installation des signierten Builds und der Migrationstest mit synthetischen Daten belegen keine Prüfung persönlicher Geräteinhalte. Screenshots, Testdatenbanken, Zugangsdaten und Binärbibliotheken gehören nicht zum Commit.

Nach der Sichtprüfung wurden die sichtbaren Feldbeschriftungen, die Bestätigungsaktion und der Warntext zur Reise präzisiert. Die beiden betroffenen UI-Tests bestanden erneut. Die letzte Änderung betrifft das Unterbrechen laufender Sprachausgabe bei Änderungen im Gedächtnis. Inaktive Audioausgabe wird dabei nicht mehr deaktiviert. Alle 14 Kerntests bestanden danach erneut auf Gerät und Simulator, die vorherige Audiowarnung trat im Gerätelauf nicht mehr auf. Die sieben UI-Tests stammen aus dem vollständigen Lauf vor dieser letzten Änderung. Die Signatur wurde geprüft und die Installation von Build 2 über das Geräteinventar bestätigt. Ab dem ersten Integrationsbuild bis zur letzten Geräteinstallation vergingen rund 15 Minuten.
