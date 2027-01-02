# Küchenzauber-Rezeptdatei, Version 1

Dateiendung: `.kuechenzauber`  
MIME-Typ: `application/vnd.kuechenzauber.recipe+json`

Die Datei ist UTF-8-JSON, ohne BOM; sie enthält genau ein Rezept und keine
Kontodaten, Favoriten, Kopplungsschlüssel oder Kochfortschritte. Android kann
den MIME-Typ auf `application/octet-stream` ändern. Küchenzauber prüft deshalb
den tatsächlichen Inhalt immer vor der Anzeige und dem Speichern.

## Struktur

Das vollständige Beispiel befindet sich in
`test/fixtures/Nudeln-mit-Tomatensugo.kuechenzauber`.

- Wurzel: `format: "kuechenzauber-recipe"`, ganzzahlige `version: 1`,
  `id` (1–100 ASCII-Zeichen, A–Z, a–z, 0–9, Unterstrich, Bindestrich; vorzugsweise
  eine zufällige 32-stellige Hex-ID) und `recipe` (Objekt).
- Pflichtfelder im Rezept: `name` (nicht leer), `portions` (positive ganze Zahl),
  `durationMinutes` (nichtnegative ganze Zahl, 0 für unbekannt),
  `hashtags` (Liste von Strings ohne führendes #), `ingredients` (Liste)
  und `steps` (Liste).
- Zutaten: `amount`, `unit`, `name` sind Strings. Menge und Einheit
  dürfen leer sein; Mengen als Dezimalzahl-String sind skalierbar.
- Schritte: `text`, `id` (stabile, eindeutige String-ID; empfohlen für alle
  Schritte), `timerSeconds` (nichtnegative ganze Zahl oder null),
  `estimatedMinutes` (nichtnegative ganze Zahl oder null) und
  `passive` (boolescher Wert). Die Reihenfolge der Schritte innerhalb eines
  Strangs ist verbindlich.
- Für parallele Stränge zusätzlich `trackNames` (eindeutige, nicht leere Namen),
  `trackDependencies` (Objekt mit genau einem Eintrag je Strang; jeder Wert ist
  die Liste der vorher abzuschließenden Stränge) und `track` in jedem Schritt.
  Die Namen sind im ganzen Dokument identisch; keine Zyklen.
  Für einen rein seriellen Ablauf diese drei Felder weglassen.
- Optional `sourceUrl` als HTTP(S)-URL der Originalquelle. Die App speichert
  den Link nur als Text und ruft ihn nicht automatisch auf.
- Keine geschätzten Mengen, Timer oder Ablaufzeitangaben als exakte Werte ausgeben,
  wenn diese nicht aus der Quelle folgen; bei extern aufbereiteten Rezepten
  Schätzungen im Anleitungstext kennzeichnen.
- Dateien für einzelne Rezepte sind auf 2 MiB begrenzt.

## Abgrenzung zum bisherigen JSON-Export

Das bestehende Sammelformat (`format: "kuechenzauber"`, `version: 1`,
`recipes: [{"id": "...", "recipe": {...}}]`) bleibt unverändert.
Es wird weiterhin über den Menüpunkt „Rezepte importieren“ eingelesen.
Der gleiche Menüpunkt akzeptiert auch einzelne Rezeptdateien.
Die bisherige Duplikatbehandlung bei Sammelexporten bleibt erhalten.

## Android-Praxistest

1. Ein bestehendes Rezept öffnen, oben rechts „Rezept teilen“ antippen,
   WhatsApp auswählen und die Datei als Dokument an ein zweites Testgerät schicken.
2. Auf dem zweiten Gerät (Version 0.9.1 oder neuer) die Datei antippen bzw.
   „Öffnen mit“ / „Teilen“ und Küchenzauber auswählen.
3. Bei gestoppter und bei bereits laufender App testen. Ist eine Bearbeitungs-
   oder Kochansicht offen, wartet das Rezept auf die Rückkehr zur Sammlung.
4. Importdialog abbrechen (keine Änderung), danach bestätigen (Rezept erscheint).
5. Erneut teilen und importieren: als Kopie importieren bzw. Ersetzen testen.
   Bei offenen Sync-Änderungen und mehrdeutigen Namensduplikaten ist Ersetzen
   nicht verfügbar.
6. Das importierte Rezept öffnen und beide Kochstränge, Voraussetzungen, Timer,
   Portionsskalierung sowie eine eventuelle Quellen-URL prüfen.
7. Auch ohne Family Link und mit Family Link testen. Den bisherigen JSON-
   Sammelimport und -export prüfen.
8. Eine beliebige fremde Datei, die Android eventuell ebenfalls an Küchenzauber
   weiterleitet, muss ohne Speicherung abgelehnt werden.

Der freie MIME-Typ wird von manchen Android-Apps als generischer Dateityp
behandelt. Ob WhatsApp beim Antippen sofort die App-Auswahl öffnet, hängt von
WhatsApp, dem Dateianbieter und Android ab. Der interne Dateiimport ist ein
Fallback; es werden keine WhatsApp-internen APIs benötigt.
