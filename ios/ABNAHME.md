# Percepta für iPhone · Definition of Done

Bauumfang vom 19. Dezember 2026. Abnahme je Fähigkeit, keine pauschale Navigationsfreigabe.

1. Lokaler Kern. Reise, Einkauf, zeitlich begrenztes Wissen und Erinnerungen überstehen Unterbrechungen. Getrennte Orte, Löschung und Rücknahme prüfen.
2. Wahrnehmung. Lokales Lesen, Bildausschnitt und Sprache mit Alternativen. Niemals aus einer unsicheren Fahrzeuganzeige eine Richtung bestätigen.
3. Kosten. Livevideo erst nach Zustimmung und serverseitiger Reservierung. Stopp, Fehler und doppelte Abrechnung testen.
4. App. Simulatorlauf mit großen Schriften, Neustart und Ausfall, Gerätebuild und echte Hardware getrennt dokumentieren. Keine Freigabe allein nach erfolgreichem Build.

## Build 4 · 19. Dezember 2026

[Ein Livegespräch mit App-Aktionen](GESPRAECH.md) ersetzt die getrennten Sprachwege. Maßgeblich sind ausgeführte, erneut gelesene Änderungen und der getrennte Abruf einer Angabe aus einer Testdatenbank. Die praktische Abnahme ohne Sicht bleibt offen.

## Build 3 · 19. Dezember 2026

[Sprachdialog und Live-Nachweise](SPRACHABNAHME.md) ergänzen die nachstehenden historischen Stände. Das frühere Kriterium „Ansage hörbar“ reicht für eine Aufgabe ohne Sicht nicht aus. Einstieg, Rückfrage, Ausführung, Fehler, Rücknahme und Ende müssen bei abgedecktem Display gelingen. Eine gestellte Sprachaufnahme ersetzt kein Livegespräch. Ein erfolgreicher WebRTC-Verbindungsaufbau ersetzt keinen empfangenen Ton. Die Messreihen unter „Verbindliche Abnahme“ bleiben offen.

## Build 2 · 19. Dezember 2026

[Kapitel 6 und Weltgraph DB](GEDAECHTNIS.md) dokumentiert die Migration, persönliche Einstellungen, die Konflikt- und Löschtests und die Grenzen der Prüfung. Die frühere Angabe zur reinen Namenszuordnung ist überholt. Die unten aufgeführten offenen Produktkriterien gelten weiter.

## Build 1 · Entscheidung vom 19. Dezember 2026

**Installierbare Testfassung. Die Freigabe zur Alltagsnutzung bleibt offen.** Erfolgreiche Tests belegen nur den jeweils genannten Umfang. [Startanleitung](README.md)

| Kriterium | Nachweis | Grenze |
|---|---|---|
| Reise erhalten und beenden | Neustart mit pausierter Reise, Orientierungspunkt und zwei Arten von Hinweisen. Reiseende entfernt ausschließlich den Reisehinweis. UI-Ablauf mit Ziel, Pause und Fortsetzen. | Weder Fahrplandaten noch tatsächliche Haltestellenerkennung. Übergabe an Karten, Diktat und Standortabfrage im Feld offen. |
| Ziele und Wissen trennen | 30 Zeitgrenzen mit zwei Filialen, Löschen, Neustart, beschädigte Datei und Backup-Ausschluss geprüft. | Gleichnamige Orte brauchen unterschiedliche Bezeichnungen. Es gibt keinen automatischen Ortsabgleich. |
| Fahrzeuganzeige | Gegenproben mit identischer Linie und Ost/West, Tor 1/2, vertauschten Ziffern und fehlendem Ziel. Nur manueller Textvergleich einer Einzelzeile. | Keine automatische Richtungsansage. Vor einer solchen Funktion sind wechselnde Fahrzeuge, Bewegung und Gegenlicht an echten Anzeigen zu prüfen. |
| Alltag | Einkauf hinzufügen, abhaken und zurücknehmen. Echte Vision-Erkennung auf künstlicher Karte. Sperrbildschirmtext ohne persönlichen Inhalt. | Keine Zusicherung für reale Preise, Fristen, Summen, Medikamentenangaben oder Zustellung. Bildfrage und Kameraführung auf Hardware offen. |
| Bedienung | UI-Tests mit synthetischen Daten und Bildschirmaufnahmen. Start und Reise mit großer Schrift. Dunkelmodus am Start separat angesehen. | Keine vollständige VoiceOver- oder Tagesabnahme. Die Aufnahmeprüfung bewertet nur die Darstellung. |
| Kontoschutz | Vier lokale Servertests. Darunter ungültige Beträge, paralleler Start, Reservierung, zweimaliger Stopp, Rückgabe von 49 aus 60 Sekunden und Abbruch während des Aufbaus. | Simulierter Anbieter. Keine produktive Aktivierung. Netzabbruch, WebRTC-Audio, echte Endbelege und Kostenabgleich bleiben offen. |
| Installation | Signierter Release-Build 1.0.0 (1) auf iPhone 16 Pro Max installiert und über Geräteinventar bestätigt. Sieben Kerntests im Test-Build auf demselben Gerät bestanden. | Keine Veröffentlichung, kein TestFlight. Die Installation belegt keinen Praxistest. |

## Verbindliche Abnahme vor einer Freigabe

Jeweils einmal mit VoiceOver und separat mit großer Schrift auf jedem unterstützten Gerätetyp durchführen. Pro Aufgabe Erfolg, selbst gewählte Nachfrage, erzwungene Hilfe, Abbruch, falsche Gewissheit oder ungeklärtes Ergebnis erfassen. Unbekannte Fahrtrichtung ist eine zulässige Nichtantwort und zählt als unerreichtes Ziel.

1. Reisetag. Ziel diktieren, Eingang merken, Karten öffnen, zurückkehren, Verbindung verlieren, letzten bestätigten Punkt mit Zeitpunkt abrufen, Aushang lesen, Gegenrichtung vorlegen, jemanden fragen, Reisehinweis setzen, pausieren und beenden. Ohne Netz und bei verweigerter Berechtigung muss die lokale Aufgabe erhalten bleiben.
2. Alltagstag. Erinnerung einrichten, Einkauf korrigieren, Filiale wechseln, abgelaufenen Hinweis und gelöschte Notiz ausschließen. Etikett, Speisekarte, Rechnung und Brief lesen. Gezielt nachfragen, wiederholen, Aufnahme verwerfen. Ein erschöpftes Zeitkonto darf den lokalen Ablauf nicht unterbrechen.
3. Messung. Mindestens 95 von 100 lokalen Rückmeldungen binnen 0,3 Sekunden und 100 von 100 Sprachstopps innerhalb einer Sekunde. Mit Netzwerkprotokoll prüfen, dass lokal keine Medien abfließen und nach bestätigtem Liveende kein Medienpaket gesendet wird. Bei Stopp, Netzverlust und Zeitablauf den Endbeleg sekundengenau mit dem Konto abgleichen. Fehlende Belege bleiben gesperrt. Keine dieser Messreihen wurde durch einen Unit-Test ersetzt.

## Befunde aus der Entwicklung

Die Standardrevision der Texterkennung lieferte im Simulator kein nutzbares Ergebnis. Nur dort wird die ältere Vision-Revision 2 mit einer SDK-Warnung verwendet. Auf dem Gerät lief die aktuelle Standardrevision. Frühe UI-Läufe fanden verdeckte Aktionen, zu früh erstellte Aufnahmen und vermischte Testdaten. Die Tests haben nun eigene Journale, warten auf die Ansicht und scrollen bei Bedarf. Der Kopf des Startbildschirms stapelt sich bei großer Schrift. Der Einkauf schließt nach dem Hinzufügen die Tastatur. Die Reiseansicht erklärt das Verhalten bei Pause und Uhrzeiterinnerungen.

## Abschlusslauf

Am 19. Dezember 2026 bestanden im iPhone-17-Simulator sieben Kern- und fünf Oberflächentests. Elf Bildschirmaufnahmen wurden gesichtet. Bei großer Schrift wird der lange Platzhalter für den Zwischenhalt gekürzt. Die vollständige Bezeichnung liegt als Bedienungshilfe vor. Die sieben wiederholten Gerätetests sind dieselben Kernfälle. Vier weitere Tests betreffen den Server. Vom ersten protokollierten Xcode-Build bis zum Abschluss der technischen Prüfung vergingen rund 14 Minuten.
