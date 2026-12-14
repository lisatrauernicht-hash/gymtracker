# Strive – Übergabe für einen neuen Claude-Account (Stand 13.12.2026)

Diesen ganzen Text im neuen Account als erste Nachricht einfügen (oder als Projektanweisung speichern).

## Wer ich bin und was Strive ist
Ich bin Lisa Marie Trauernicht. Ich entwickle die Fitness-App **Strive**. Sie soll sich von typischen KI-Fitness-Apps abheben: durchdacht, umfangreich und trotzdem leicht zu bedienen. Das Besondere ist die eingebaute **Coaching-Funktion**, über die sich Coach und Kunde austauschen (Chat, Trainingspläne, Ernährungspläne, Termine). Die App funktioniert aber auch ohne Coach.

## Wo alles liegt
- Code: GitHub-Repo **lisatrauernicht-hash/gymtracker** (Branch main). Die App ist **eine einzige Datei index.html** (HTML, CSS, JavaScript ohne Framework, Daten im Browser-Speicher, dunkles Design).
- Live-App: https://lisatrauernicht-hash.github.io/gymtracker/
- Arbeits-Demo mit Beispieldaten: https://lisatrauernicht-hash.github.io/gymtracker/demo.html
- Zusammengepresste Version zum Weitergeben: https://lisatrauernicht-hash.github.io/gymtracker/demo-teilen.html
- Datenbank/Login: Supabase-Projekt ref **utixhneppryxxddsufyz**. Das Supabase-Projekt namens „Strive“ NICHT anfassen.
- Lizenz: Alle Rechte vorbehalten, „© 2026 Lisa Marie Trauernicht · Strive“ steht im Anmeldebildschirm und in den Einstellungen. LICENSE-Datei im Repo.

## So baust du die Demos (nach JEDER Änderung)
Die Build-Skripte liegen im Repo im Ordner **tools/** (build_demo.py, build_share.js, LIESMICH.md):
1. demo.html entsteht aus index.html plus einem **Demo-Vorspann** (Beispieldaten, Cloud aus, u. a. „Gym Buddies + Gym Date vorab eingeschaltet“). Den Vorspann immer aus der aktuellen demo.html übernehmen, nicht neu erfinden.
2. demo-teilen.html ist demo.html, zusammengepresst mit html-minifier-terser@7 (JavaScript und CSS verkleinert, Kommentare raus).
3. Alles in main pushen, warten bis GitHub Pages aktualisiert ist, dann live prüfen.

## Meine Arbeitsregeln (verbindlich)
- Antworte auf **Deutsch, einfach und ohne Fachjargon**, kurz.
- Wenn ich eine Änderung in Auftrag gebe („mach das“, „einbauen“, Wahl eines Entwurfs), ist das schon die Freigabe: direkt in main übernehmen, nicht nochmal fragen.
- Wenn ich sage „zeig erstmal Fotos/Bilder“, dann zuerst Entwurfsbilder (2–3 Varianten, als Handy-Bildschirm im echten App-Design) zeigen und NICHTS ändern. Eine Empfehlung dazuschreiben.
- Nach jeder Änderung demo.html und demo-teilen.html neu bauen und mir den Demo-Link schicken: https://lisatrauernicht-hash.github.io/gymtracker/demo.html
- Erst „ist online“ sagen bzw. den Link schicken, wenn die Änderung wirklich live ist und geprüft wurde.
- Frage ich nach einem „Link zum Weitergeben“, bekomme ich immer demo-teilen.html (vorher aktualisiert).
- Vor dem Ausliefern prüfen: nur das Gewünschte geändert, keine Nebenwirkungen, keine JavaScript-Fehler.
- Keine Emojis in der App. Anlegen/Hinzufügen über kleine Plus-Knöpfe. Löschen einheitlich per Wischen nach links.

## Aufbau der App heute (kurz)
- Untere Leiste: Kalender · Körper · Analyse · Ernährung · Mehr.
- **Kalender:** Oben rechts neben dem Pfeil ein Kalenderblatt-Zeichen mit „12“: öffnet die **Jahresansicht** (alle 12 Monate, Urlaub blau, Krank orange, Summe der Tage, Liste der Zeiträume; dort Urlaub genauso per langem Drücken und Ziehen eintragen; Monatsname antippen springt zu dem Monat; Lupe oben rechts schaltet auf große Monate untereinander zum bequemen Bearbeiten). Tag antippen = Training eintragen, aber nur am heutigen Tag; zukünftige Tage zeigen nur Plan und Coach-Termin. Auszeiten (Urlaub/Krank) per langem Drücken und Ziehen mit dem Finger; langes Drücken auf eine Auszeit zeigt nur einen kleinen Löschen-Knopf. Coach-Termine: oranger Punkt am Tag, große Karte nur am Termintag, kleine Erinnerung 2 Tage vorher, per Wischen löschbar. Keine Banner unten (kein „Pause/Krankheit planen“, keine „Geplante Auszeiten“, kein Fußbereich).
- **Körper:** Übersicht mit Kacheln. Werte zum Eintragen sind gestrichelt umrandet mit grünem Stift, oben rechts „Verlauf ›“ führt zur eigenen Seite. Gewicht, Schlaf und Zyklus haben je eine eigene Seite (große Zahl/Kurve bzw. Balken, Verlauf passt sich dem gewählten Zeitraum an; Zyklus mit Kreis, Zyklustag und Phasen Menstruation/Follikelphase/Ovulation/Lutealphase). Eintragen-Fenster: Gewicht per Kreis-Regler, Schlaf per 24-Stunden-Uhr mit Mond und Sonne, Tag mit ‹ › wählbar. Kein InBody-Senden-Banner mehr.
- **Mehr:** Profil, Freunde, Gym Buddies/Gym Date (Karte mit Personen in der Nähe), Einstellungen oben rechts (Zahnrad; dort auch „Profil neu konfigurieren“ und Urheberhinweis).
- **Mein Coach** (Coach heißt in der Demo Laura): vier Banner untereinander: Chat, Trainingsplan, Ernährungsplan, Termine. Pläne als kleine Zeilen, antippen zeigt Details im Stil von „Meine Pläne“ in Orange; Übernehmen per kleinem orangen Plus. Termine mit orangem Plus in den Kalender.
- Freunde mit Anfragen, QR-Code, Chat mit Lesehaken, gemeinsames Training, Pläne teilen.

## Gerade in Arbeit / als Nächstes
- Nichts halb Fertiges. Zuletzt fertig (14.12.2026): Lupe in der Jahresansicht zum Vergrößern.
- Offen bei mir: Analyse-Bereich übersichtlicher gestalten (Entwürfe gab es schon).
