# Fiche App Store dans les autres langues

Traductions et adaptations des trois champs de texte de la fiche pour les **13 langues** qui s'ajoutent au français (langue principale) et à l'anglais américain, tous deux dans [APPSTORE.md](APPSTORE.md). Mis à jour le 29 novembre 2026 pour accompagner la version 1.0.1 en production. Ce fichier reste le référentiel des textes de localisation et des futures mises à jour ; la présence de chaque localisation dans App Store Connect n'est pas inventoriée ici.

## Comment les lire

- **Source.** La description française de [APPSTORE.md](APPSTORE.md) (D169), recoupée avec la fiche anglaise. Même structure, mêmes neuf blocs, mêmes listes, aucun prix et aucune mention d'essai gratuit (D171).
- **Adaptées, pas mot à mot.** Les titres, les accroches et les tournures suivent la langue. Les noms de fonctions reprennent ceux de l'app dans chaque langue (« Smart Folders » devient *Carpetas inteligentes*, *Intelligente Ordner*, *スマートフォルダ*, etc.), pour que la fiche et l'écran disent la même chose.
- **Ton** (D140). Forme proche là où elle est naturelle : *du* en allemand, *tú* en espagnol, *tu* en italien, *você* au Brésil, *tu* au Portugal. Forme polie neutre en russe, japonais, coréen et hindi, et « 你 » en chinois comme dans l'app.
- **Ponctuation** (D6). Aucun deux-points, point-virgule ni tiret dans les textes, y compris leurs formes pleine chasse. Les puces sont des « - ». Le script de contrôle le vérifie.
- **Mise en page.** Comme pour le français : texte brut, titres en majuscules (sans effet en japonais, chinois, coréen et hindi), chaque description dans un bloc de code à copier depuis le bloc et non depuis l'aperçu rendu.
- **Liens de fin.** Politique de confidentialité puis conditions d'utilisation (EULA), générés avec les libellés et les adresses de `Scripts/appstore_links.py` (règle 3.1.2).
- **Mots-clés.** Séparés par des virgules, sans espace, 100 caractères au plus. Ils ne répètent ni « Minglezy » ni les mots de la catégorie, et aucun mot n'apparaît deux fois dans la même langue (Apple n'indexe chaque mot qu'une fois). **Ils supposent un nom et un sous-titre qui ne reprennent pas ces mots** : si tu en écris un par langue, retire des mots-clés ceux qui y figurent déjà.
- **Pas de nom ni de sous-titre ici.** Tu as demandé la description, le texte promotionnel et les mots-clés. Le nom (30 caractères) et le sous-titre (30) sont aussi obligatoires pour chaque langue ajoutée : je peux les écrire à la suite.

## Longueurs

Comptées en caractères, liens de fin compris pour la description.

| Langue | Promo (170) | Mots-clés (100) | Description (4 000) |
|---|---|---|---|
| English (U.K.) | 153 | 99 | 3059 |
| German | 158 | 97 | 3230 |
| Spanish (Spain) | 165 | 98 | 3128 |
| Spanish (Mexico) | 165 | 95 | 3161 |
| Italian | 156 | 96 | 3095 |
| Portuguese (Brazil) | 162 | 97 | 3020 |
| Portuguese (Portugal) | 156 | 95 | 3084 |
| Russian | 166 | 98 | 2941 |
| Japanese | 71 | 84 | 1502 |
| Korean | 76 | 70 | 1607 |
| Hindi | 147 | 90 | 2882 |
| Chinese (Simplified) | 49 | 62 | 1178 |
| Chinese (Traditional) | 51 | 62 | 1199 |

## Avant une prochaine mise à jour

- **Pas de relecteur natif.** Comme les traductions de l'app (D140 à D142), celles-ci sont faites par Claude. À faire relire en priorité : l'hindi, le coréen, le chinois traditionnel, le russe et le portugais du Portugal.
- **Mots-clés à vérifier.** Ce sont des choix de vocabulaire courant, sans donnée de recherche réelle. Les affiner après les premières semaines avec les statistiques de recherche d'App Store Connect.
- **Variantes.** `es-419` correspond à « Spanish (Mexico) » dans App Store Connect, `en-GB` à « English (U.K.) ». Les autres langues portent le nom du tableau ci-dessus.
- **Légendes des captures.** Ce fichier ne traite pas les légendes proposées dans [APPSTORE.md](APPSTORE.md), qui sont en anglais. Les captures sont en anglais américain (D161) : les autres langues les réutilisent tant qu'aucune série n'est faite dans leur langue.

## Groupe d'abonnement Minglezy Plus dans les quinze langues

Référentiel à conserver dans App Store Connect, dans *Abonnements*, groupe *Minglezy Plus*, *Localisation du groupe d'abonnement*. Chaque langue demande deux champs.

- **Nom d'affichage du groupe.** « Minglezy Plus » dans toutes les langues. C'est le nom de l'offre, comme dans l'app, qui ne le traduit pas non plus.
- **Nom de l'app.** Le nom que l'écran d'achat affiche à la place de « Minglezy » seul. Il reprend « Minglezy » suivi de « Notes et tâches » dans la langue, avec les mêmes mots que les onglets de l'app. La ligne anglaise est celle de ta capture. Ni tiret, ni deux-points, ni « & ».

| Langue | Nom d'affichage du groupe (75) | Nom de l'app (30) | Longueur |
|---|---|---|---|
| Français (`fr`) | Minglezy Plus | Minglezy Notes et tâches | 24 |
| English (U.S.) (`en-US`) | Minglezy Plus | Minglezy Notes and Tasks | 24 |
| English (U.K.) (`en-GB`) | Minglezy Plus | Minglezy Notes and Tasks | 24 |
| German (`de`) | Minglezy Plus | Minglezy Notizen und Aufgaben | 29 |
| Spanish (Spain) (`es`) | Minglezy Plus | Minglezy Notas y tareas | 23 |
| Spanish (Mexico) (`es-419`) | Minglezy Plus | Minglezy Notas y tareas | 23 |
| Italian (`it`) | Minglezy Plus | Minglezy Note e attività | 24 |
| Portuguese (Brazil) (`pt-BR`) | Minglezy Plus | Minglezy Notas e tarefas | 24 |
| Portuguese (Portugal) (`pt-PT`) | Minglezy Plus | Minglezy Notas e tarefas | 24 |
| Russian (`ru`) | Minglezy Plus | Minglezy Заметки и задачи | 25 |
| Japanese (`ja`) | Minglezy Plus | Minglezy メモとタスク | 15 |
| Korean (`ko`) | Minglezy Plus | Minglezy 메모와 할 일 | 16 |
| Hindi (`hi`) | Minglezy Plus | Minglezy नोट्स और कार्य | 23 |
| Chinese (Simplified) (`zh-Hans`) | Minglezy Plus | Minglezy 笔记和任务 | 14 |
| Chinese (Traditional) (`zh-Hant`) | Minglezy Plus | Minglezy 筆記和任務 | 14 |

Comme le reste, ces traductions sont faites par Claude sans relecteur natif.

## Les deux abonnements dans les quinze langues

Référentiel à conserver dans App Store Connect, sur chaque abonnement, *Localisation de l'abonnement*, bouton « Ajouter un nom d'affichage et une description ». Le français est la ligne de `StoreKit/Minglezy.storekit`, l'anglais américain en est la traduction directe.

- **Limites.** La fenêtre d'App Store Connect affiche 35 caractères pour le nom et 55 pour la description. J'ai gardé **30 et 45**, les limites habituelles, pour être sûr de passer si l'affichage est trompeur. Rien n'est plus long.
- **Mots.** Ceux de l'app et de la fiche, par exemple *funciones* en Espagne, *recursos* au Brésil et *funcionalidades* au Portugal. Pas de prix et pas d'essai gratuit (D171). Ni deux-points, ni point-virgule, ni tiret.
- **Cohérence.** Les deux abonnements de chaque langue ont le même nom à un mot près (annuel ou mensuel), pour que l'écran d'achat les distingue d'un coup d'œil.

### Abonnement annuel (`com.minglezy.plus.yearly`)

| Langue | Nom d'affichage | Description | Nom / desc. |
|---|---|---|---|
| Français (`fr`) | Minglezy Plus annuel | Toutes les fonctions Plus pendant un an. | 20 / 40 |
| English (U.S.) (`en-US`) | Minglezy Plus Yearly | All Plus features for a full year. | 20 / 34 |
| English (U.K.) (`en-GB`) | Minglezy Plus Yearly | All Plus features for a full year. | 20 / 34 |
| German (`de`) | Minglezy Plus jährlich | Alle Funktionen von Plus für ein ganzes Jahr. | 22 / 45 |
| Spanish (Spain) (`es`) | Minglezy Plus anual | Todas las funciones Plus durante un año. | 19 / 40 |
| Spanish (Mexico) (`es-419`) | Minglezy Plus anual | Todas las funciones Plus durante un año. | 19 / 40 |
| Italian (`it`) | Minglezy Plus annuale | Tutte le funzioni Plus per un anno intero. | 21 / 42 |
| Portuguese (Brazil) (`pt-BR`) | Minglezy Plus anual | Todos os recursos Plus por um ano inteiro. | 19 / 42 |
| Portuguese (Portugal) (`pt-PT`) | Minglezy Plus anual | Todas as funcionalidades Plus durante um ano. | 19 / 45 |
| Russian (`ru`) | Minglezy Plus на год | Все функции Plus на целый год. | 20 / 30 |
| Japanese (`ja`) | Minglezy Plus 年額 | Plusのすべての機能を1年間使えます。 | 16 / 20 |
| Korean (`ko`) | Minglezy Plus 연간 | 모든 Plus 기능을 1년 동안 이용하세요. | 16 / 24 |
| Hindi (`hi`) | Minglezy Plus वार्षिक | पूरे एक साल के लिए Plus की सभी सुविधाएँ। | 21 / 40 |
| Chinese (Simplified) (`zh-Hans`) | Minglezy Plus 年度 | 一整年使用全部 Plus 功能。 | 16 / 16 |
| Chinese (Traditional) (`zh-Hant`) | Minglezy Plus 年度 | 一整年使用全部 Plus 功能。 | 16 / 16 |

### Abonnement mensuel (`com.minglezy.plus.monthly`)

| Langue | Nom d'affichage | Description | Nom / desc. |
|---|---|---|---|
| Français (`fr`) | Minglezy Plus mensuel | Toutes les fonctions Plus, mois après mois. | 21 / 43 |
| English (U.S.) (`en-US`) | Minglezy Plus Monthly | All Plus features, month after month. | 21 / 37 |
| English (U.K.) (`en-GB`) | Minglezy Plus Monthly | All Plus features, month after month. | 21 / 37 |
| German (`de`) | Minglezy Plus monatlich | Alle Funktionen von Plus, Monat für Monat. | 23 / 42 |
| Spanish (Spain) (`es`) | Minglezy Plus mensual | Todas las funciones Plus, mes a mes. | 21 / 36 |
| Spanish (Mexico) (`es-419`) | Minglezy Plus mensual | Todas las funciones Plus, mes a mes. | 21 / 36 |
| Italian (`it`) | Minglezy Plus mensile | Tutte le funzioni Plus, mese dopo mese. | 21 / 39 |
| Portuguese (Brazil) (`pt-BR`) | Minglezy Plus mensal | Todos os recursos Plus, mês a mês. | 20 / 34 |
| Portuguese (Portugal) (`pt-PT`) | Minglezy Plus mensal | Todas as funcionalidades Plus, mês a mês. | 20 / 41 |
| Russian (`ru`) | Minglezy Plus на месяц | Все функции Plus, месяц за месяцем. | 22 / 35 |
| Japanese (`ja`) | Minglezy Plus 月額 | Plusのすべての機能を月ごとに使えます。 | 16 / 21 |
| Korean (`ko`) | Minglezy Plus 월간 | 모든 Plus 기능을 매달 이용하세요. | 16 / 21 |
| Hindi (`hi`) | Minglezy Plus मासिक | हर महीने Plus की सभी सुविधाएँ। | 19 / 30 |
| Chinese (Simplified) (`zh-Hans`) | Minglezy Plus 月度 | 按月使用全部 Plus 功能。 | 16 / 15 |
| Chinese (Traditional) (`zh-Hant`) | Minglezy Plus 月度 | 按月使用全部 Plus 功能。 | 16 / 15 |

## English (U.K.) (`en-GB`)

**Texte promotionnel** (153 sur 170)

```
Write first, organise later. Notes, tasks and a calendar in one calm place that works offline, syncs with iCloud and never asks you to create an account.
```

**Mots-clés** (99 sur 100)

```
notepad,reminders,checklist,diary,planner,organiser,journal,markdown,offline,icloud,todo,transcribe
```

**Description** (3059 sur 4 000)

```
Minglezy is where you capture your ideas, notes and tasks. Everything in one place, without having to figure out where it belongs.

WRITE FREELY

Tap the pencil and start writing. No account required. When you first open the app, choose a template that fits your needs, whether it's for personal life, studies, work or your projects. Or simply start with a blank page. Your notes are saved automatically.

ORGANISE YOUR WAY

Group your notes and tasks into folders to keep everything organised. Active tasks always stay at the top of each folder, followed by your notes.

TURN IDEAS INTO ACTION

Create a task in seconds. Add a due date, a priority, a reminder that works offline and a repeat schedule. See all your dated tasks in a calendar, alongside your events if you choose to allow calendar access.

FIND WHAT YOU NEED

Search instantly across the titles and contents of your notes and tasks, even offline. Search recognises words regardless of accents or capital letters.

TAKE IT WITH YOU

Your data stays on your iPhone and is always available, even without an internet connection. Turn on iCloud to access your notes on your other iPhones, too. If you edit the same note on two iPhones before they sync, Minglezy keeps both versions.

YOUR DATA STAYS PRIVATE

The text in your notes and tasks is end-to-end encrypted in your private iCloud space. Only you can read it, not even us.

Export your notes as Markdown files, including their images, and your tasks as CSV files. You can also export individual notes as PDFs.

ALL FEATURES

- Notes with titles, lists, checklists, tables, photos, drawings, audio recordings, PDFs and links.
- Tasks with due dates, priorities, reminders and repeat schedules.
- Task calendar with optional integration of your events.
- Folders, pinned notes and Recently Deleted with 30-day retention.
- Instant search across notes and tasks.
- iCloud sync with no Minglezy account required.
- Markdown, CSV and PDF exports.
- 15 languages, Dark Mode and larger text support.

FREE, WITHOUT COMPROMISE

Minglezy is free, with no ads and no limit on the number of notes you can create. iCloud sync and export features are also free, even without a subscription.

MINGLEZY PLUS

Want to take your organisation further? Minglezy Plus unlocks advanced features to help you get even more out of your notes and tasks.

- Locked notes, with titles still visible in search.
- Smart Folders.
- Search inside images and PDFs.
- Multiple reminders per task.
- Smart task lists.
- Time blocking.
- Custom repeat schedules.
- Built-in calculations.
- Function graphs.
- Audio transcription.

Choose a monthly or yearly subscription. Prices are displayed in the App Store in your local currency. Subscriptions renew automatically unless cancelled and can be managed or cancelled in your Apple Account settings.

Even after your subscription ends, everything you created with Plus remains available.

PRIVACY POLICY

https://minglezy.pages.dev/en-gb/

TERMS OF USE (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## German (`de`)

**Texte promotionnel** (158 sur 170)

```
Erst schreiben, dann ordnen. Notizen, Aufgaben und Kalender an einem ruhigen Ort, der offline funktioniert, mit iCloud synchronisiert und kein Konto verlangt.
```

**Mots-clés** (97 sur 100)

```
Notizblock,Erinnerungen,Checkliste,Planer,Organizer,Tagebuch,Markdown,offline,iCloud,ToDo,Scanner
```

**Description** (3230 sur 4 000)

```
Minglezy ist der Ort für deine Ideen, Notizen und Aufgaben. Alles an einer Stelle, ohne dass du überlegen musst, wohin es gehört.

SCHREIBE FREI

Tippe auf den Stift und schreib los. Du brauchst kein Konto. Beim ersten Start wählst du eine Vorlage, die zu dir passt, ob für dein Privatleben, dein Studium, deine Arbeit oder deine Projekte. Oder du beginnst mit einer leeren Seite. Deine Notizen werden automatisch gesichert.

ORDNE ES, WIE DU WILLST

Fasse deine Notizen und Aufgaben in Ordnern zusammen, damit deine Ideen gut sortiert bleiben. Offene Aufgaben stehen immer oben in jedem Ordner, danach folgen deine Notizen.

VON DER IDEE ZUR TAT

Lege in Sekunden eine Aufgabe an. Füge eine Fälligkeit, eine Priorität, eine Erinnerung, die auch offline funktioniert, und eine Wiederholung hinzu. Deine Aufgaben mit Datum findest du in einem Kalender, auf Wunsch neben deinen Terminen, wenn du den Zugriff erlaubst.

FINDE, WAS DU SUCHST

Die Suche durchsucht sofort die Titel und Inhalte deiner Notizen und Aufgaben, auch offline. Sie erkennt Wörter unabhängig von Akzenten und Groß- und Kleinschreibung.

ALLES IMMER DABEI

Deine Daten bleiben auf deinem iPhone und sind auch ohne Netz verfügbar. Aktiviere iCloud, um deine Notizen auch auf deinen anderen iPhones zu haben. Bearbeitest du dieselbe Notiz auf zwei iPhones, bevor sie sich abgleichen, behält Minglezy beide Versionen.

DEINE DATEN BLEIBEN PRIVAT

Der Text deiner Notizen und Aufgaben ist in deinem privaten iCloud-Bereich Ende-zu-Ende-verschlüsselt. Nur du kannst ihn lesen, nicht einmal wir.

Du kannst deine Notizen samt Bildern als Markdown und deine Aufgaben als CSV exportieren. Auch einzelne Notizen lassen sich als PDF exportieren.

ALLE FUNKTIONEN

- Notizen mit Titeln, Listen, Checklisten, Tabellen, Fotos, Zeichnungen, Audioaufnahmen, PDFs und Links.
- Aufgaben mit Fälligkeiten, Prioritäten, Erinnerungen und Wiederholungen.
- Kalender für Aufgaben, auf Wunsch mit deinen Terminen.
- Ordner, angeheftete Notizen und Zuletzt gelöscht mit 30 Tagen Aufbewahrung.
- Sofortsuche in Notizen und Aufgaben.
- iCloud-Synchronisierung ohne Minglezy-Konto.
- Export als Markdown, CSV und PDF.
- 15 Sprachen, Dunkelmodus und größerer Text.

KOSTENLOS, OHNE KOMPROMISSE

Minglezy ist kostenlos, ohne Werbung und ohne Begrenzung der Notizen. iCloud-Synchronisierung und Export bleiben auch ohne Abo kostenlos.

MINGLEZY PLUS

Du willst mehr? Minglezy Plus schaltet erweiterte Funktionen frei, damit du noch besser den Überblick behältst.

- Gesperrte Notizen, bei denen nur der Titel in der Suche erscheint.
- Intelligente Ordner.
- Suche in Bildern und PDFs.
- Mehrere Erinnerungen pro Aufgabe.
- Intelligente Aufgabenlisten.
- Zeitblöcke.
- Eigene Wiederholungen.
- Integrierte Berechnungen.
- Graphen.
- Audiotranskription.

Wähle ein Monats- oder Jahresabo. Die Preise zeigt der App Store in deiner Währung an. Das Abo verlängert sich automatisch und lässt sich in den Einstellungen deines Apple Accounts verwalten oder kündigen.

Auch nach dem Ende des Abos bleibt alles verfügbar, was du mit Plus erstellt hast.

DATENSCHUTZERKLÄRUNG

https://minglezy.pages.dev/de/

NUTZUNGSBEDINGUNGEN (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Spanish (Spain) (`es`)

**Texte promotionnel** (165 sur 170)

```
Escribe primero, organiza después. Notas, tareas y calendario en un espacio sereno que funciona sin conexión, se sincroniza con iCloud y no te pide crear una cuenta.
```

**Mots-clés** (98 sur 100)

```
agenda,recordatorios,pendientes,planificador,organizador,diario,markdown,icloud,escáner,estudiante
```

**Description** (3128 sur 4 000)

```
Minglezy es el lugar donde reúnes tus ideas, notas y tareas. Todo en un mismo sitio, sin tener que pensar dónde guardarlo.

ESCRIBE CON LIBERTAD

Toca el lápiz y empieza a escribir. No necesitas crear ninguna cuenta. La primera vez que abras la app, elige una plantilla que se adapte a ti, ya sea para tu vida personal, tus estudios, tu trabajo o tus proyectos. O empieza con una página en blanco. Tus notas se guardan automáticamente.

ORGANIZA A TU MANERA

Agrupa tus notas y tareas en carpetas para tenerlo todo ordenado. Las tareas pendientes aparecen siempre arriba en cada carpeta, seguidas de tus notas.

DE LA IDEA A LA ACCIÓN

Crea una tarea en un instante. Añade un vencimiento, una prioridad, un recordatorio que funciona sin conexión y una repetición. Encuentra tus tareas con fecha en un calendario, junto a tus eventos si das permiso.

ENCUENTRA LO QUE BUSCAS

La búsqueda recorre al instante los títulos y el contenido de tus notas y tareas, incluso sin conexión. Reconoce las palabras sin importar los acentos ni las mayúsculas.

LLÉVATELO TODO

Tus datos se quedan en tu iPhone y están disponibles aunque no tengas red. Activa iCloud para tener tus notas en tus otros iPhone. Si modificas la misma nota en dos iPhone antes de que se sincronicen, Minglezy conserva las dos versiones.

TUS DATOS SON PRIVADOS

El texto de tus notas y tareas está cifrado de extremo a extremo en tu espacio privado de iCloud. Solo tú puedes leerlo, ni siquiera nosotros.

Puedes exportar tus notas en Markdown con sus imágenes y tus tareas en CSV. También puedes exportar una nota suelta en PDF.

TODAS LAS FUNCIONES

- Notas con títulos, listas, casillas, tablas, fotos, dibujos, audios, PDF y enlaces.
- Tareas con vencimientos, prioridades, recordatorios y repeticiones.
- Calendario de tareas e integración opcional de tus eventos.
- Carpetas, notas fijadas y Eliminados recientemente con 30 días de conservación.
- Búsqueda instantánea en notas y tareas.
- Sincronización con iCloud sin cuenta de Minglezy.
- Exportación en Markdown, CSV y PDF.
- 15 idiomas, modo oscuro y texto más grande.

GRATIS, SIN CONCESIONES

Minglezy es gratis, sin publicidad y sin límite de notas. La sincronización con iCloud y la exportación siguen siendo gratuitas, incluso sin suscripción.

MINGLEZY PLUS

¿Quieres ir más lejos? Minglezy Plus desbloquea funciones avanzadas para organizarte todavía mejor.

- Notas bloqueadas en las que solo el título aparece en la búsqueda.
- Carpetas inteligentes.
- Búsqueda dentro de imágenes y PDF.
- Varios recordatorios por tarea.
- Listas de tareas inteligentes.
- Bloques de tiempo.
- Repeticiones personalizadas.
- Cálculos integrados.
- Gráficas.
- Transcripción de audio.

Elige una suscripción mensual o anual. El App Store muestra los precios en tu moneda local. La suscripción se renueva automáticamente y puedes gestionarla o cancelarla en los ajustes de tu cuenta de Apple.

Aunque termine tu suscripción, lo que creaste con Plus sigue disponible.

POLÍTICA DE PRIVACIDAD

https://minglezy.pages.dev/es/

TÉRMINOS DE USO (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Spanish (Mexico) (`es-419`)

**Texte promotionnel** (165 sur 170)

```
Escribe primero, organiza después. Notas, tareas y calendario en un espacio sereno que funciona sin conexión, se sincroniza con iCloud y no te pide crear una cuenta.
```

**Mots-clés** (95 sur 100)

```
agenda,recordatorios,pendientes,planeador,organizador,diario,markdown,icloud,escáner,estudiante
```

**Description** (3161 sur 4 000)

```
Minglezy es el lugar donde reúnes tus ideas, notas y tareas. Todo en un mismo sitio, sin tener que pensar dónde guardarlo.

ESCRIBE LIBREMENTE

Toca el lápiz y empieza a escribir. No necesitas crear ninguna cuenta. La primera vez que abras la app, elige una plantilla que se adapte a ti, ya sea para tu vida personal, tus estudios, tu trabajo o tus proyectos. O empieza con una página en blanco. Tus notas se guardan automáticamente.

ORGANIZA A TU MODO

Agrupa tus notas y tareas en carpetas para mantener todo organizado. Las tareas pendientes siempre aparecen arriba en cada carpeta, seguidas de tus notas.

DE LA IDEA A LA ACCIÓN

Crea una tarea en un instante. Agrega un vencimiento, una prioridad, un recordatorio que funciona sin conexión y una repetición. Encuentra tus tareas con fecha en un calendario, junto con tus eventos si das permiso.

ENCUENTRA LO QUE BUSCAS

La búsqueda recorre al instante los títulos y el contenido de tus notas y tareas, incluso sin conexión. Reconoce las palabras sin importar los acentos ni las mayúsculas.

LLÉVALO TODO CONTIGO

Tus datos se quedan en tu iPhone y están disponibles aunque no tengas internet. Activa iCloud para tener tus notas en tus otros iPhone. Si modificas la misma nota en dos iPhone antes de que se sincronicen, Minglezy conserva las dos versiones.

TUS DATOS SON PRIVADOS

El texto de tus notas y tareas está cifrado de extremo a extremo en tu espacio privado de iCloud. Solo tú puedes leerlo, ni siquiera nosotros.

Puedes exportar tus notas en Markdown con sus imágenes y tus tareas en CSV. También puedes exportar una nota individual en PDF.

TODAS LAS FUNCIONES

- Notas con títulos, listas, casillas, tablas, fotos, dibujos, audios, PDF y enlaces.
- Tareas con vencimientos, prioridades, recordatorios y repeticiones.
- Calendario de tareas e integración opcional de tus eventos.
- Carpetas, notas fijadas y Eliminados recientemente con 30 días de conservación.
- Búsqueda instantánea en notas y tareas.
- Sincronización con iCloud sin cuenta de Minglezy.
- Exportación en Markdown, CSV y PDF.
- 15 idiomas, modo oscuro y texto más grande.

GRATIS, SIN CONCESIONES

Minglezy es gratis, sin publicidad y sin límite de notas. La sincronización con iCloud y la exportación siguen siendo gratuitas, incluso sin suscripción.

MINGLEZY PLUS

¿Quieres ir más lejos? Minglezy Plus desbloquea funciones avanzadas para que te organices todavía mejor.

- Notas bloqueadas en las que solo el título aparece en la búsqueda.
- Carpetas inteligentes.
- Búsqueda dentro de imágenes y PDF.
- Varios recordatorios por tarea.
- Listas de tareas inteligentes.
- Bloques de tiempo.
- Repeticiones personalizadas.
- Cálculos integrados.
- Gráficas.
- Transcripción de audio.

Elige una suscripción mensual o anual. El App Store muestra los precios en tu moneda local. La suscripción se renueva automáticamente y puedes administrarla o cancelarla en la configuración de tu cuenta de Apple.

Aunque termine tu suscripción, lo que creaste con Plus sigue disponible.

POLÍTICA DE PRIVACIDAD

https://minglezy.pages.dev/es-419/

TÉRMINOS DE USO (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Italian (`it`)

**Texte promotionnel** (156 sur 170)

```
Scrivi prima, organizza dopo. Note, attività e calendario in uno spazio sereno che funziona offline, si sincronizza con iCloud e non richiede alcun account.
```

**Mots-clés** (96 sur 100)

```
agenda,promemoria,todo,elenco,taccuino,organizer,diario,markdown,icloud,studente,scanner,planner
```

**Description** (3095 sur 4 000)

```
Minglezy è il posto dove raccogli le tue idee, le tue note e le tue attività. Tutto in un unico luogo, senza doverti chiedere dove sistemarlo.

SCRIVI LIBERAMENTE

Tocca la matita e inizia a scrivere. Non serve creare nessun account. Al primo avvio scegli un modello adatto a te, che sia per la vita personale, lo studio, il lavoro o i tuoi progetti. Oppure parti da una pagina bianca. Le tue note si salvano automaticamente.

ORGANIZZA A MODO TUO

Raggruppa note e attività in cartelle per tenere in ordine le tue idee. Le attività da fare restano sempre in alto in ogni cartella, seguite dalle note.

DALL'IDEA ALL'AZIONE

Crea un'attività in un attimo. Aggiungi una scadenza, una priorità, un promemoria che funziona anche senza connessione e una ripetizione. Ritrova le attività con una data in un calendario, insieme ai tuoi eventi se lo consenti.

TROVA QUELLO CHE CERCHI

La ricerca scorre all'istante titoli e contenuti di note e attività, anche offline. Riconosce le parole senza badare ad accenti e maiuscole.

PORTA TUTTO CON TE

I tuoi dati restano sul tuo iPhone e sono disponibili anche senza rete. Attiva iCloud per ritrovare le note sugli altri tuoi iPhone. Se modifichi la stessa nota su due iPhone prima che si sincronizzino, Minglezy conserva entrambe le versioni.

I TUOI DATI RESTANO PRIVATI

Il testo di note e attività è cifrato end-to-end nel tuo spazio iCloud privato. Solo tu puoi leggerlo, nemmeno noi.

Puoi esportare le note in Markdown con le loro immagini e le attività in CSV. Puoi anche esportare una singola nota in PDF.

TUTTE LE FUNZIONI

- Note con titoli, elenchi, caselle da spuntare, tabelle, foto, disegni, audio, PDF e link.
- Attività con scadenze, priorità, promemoria e ripetizioni.
- Calendario delle attività e integrazione facoltativa dei tuoi eventi.
- Cartelle, note fissate ed Eliminati di recente con conservazione di 30 giorni.
- Ricerca istantanea in note e attività.
- Sincronizzazione iCloud senza account Minglezy.
- Esportazione in Markdown, CSV e PDF.
- 15 lingue, modalità scura e testo ingrandito.

GRATUITA, SENZA COMPROMESSI

Minglezy è gratuita, senza pubblicità e senza limiti al numero di note. Sincronizzazione iCloud ed esportazione restano gratuite, anche senza abbonamento.

MINGLEZY PLUS

Vuoi spingerti oltre? Minglezy Plus sblocca funzioni avanzate per un'organizzazione ancora più curata.

- Note bloccate di cui resta visibile nella ricerca solo il titolo.
- Cartelle smart.
- Ricerca in immagini e PDF.
- Più promemoria per attività.
- Elenchi smart di attività.
- Blocchi di tempo.
- Ripetizioni personalizzate.
- Calcoli integrati.
- Grafici.
- Trascrizione audio.

Scegli un abbonamento mensile o annuale. I prezzi sono mostrati nell'App Store nella tua valuta locale. L'abbonamento si rinnova automaticamente e puoi gestirlo o annullarlo dalle impostazioni del tuo account Apple.

Anche dopo la fine dell'abbonamento, ciò che hai creato con Plus resta disponibile.

INFORMATIVA SULLA PRIVACY

https://minglezy.pages.dev/it/

CONDIZIONI D'USO (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Portuguese (Brazil) (`pt-BR`)

**Texte promotionnel** (162 sur 170)

```
Escreva primeiro, organize depois. Notas, tarefas e calendário em um espaço tranquilo que funciona sem internet, sincroniza com o iCloud e não pede nenhuma conta.
```

**Mots-clés** (97 sur 100)

```
agenda,lembretes,todo,lista,bloco,organizador,diário,markdown,icloud,estudante,scanner,planejador
```

**Description** (3020 sur 4 000)

```
O Minglezy é o lugar onde você guarda suas ideias, notas e tarefas. Tudo em um só lugar, sem precisar pensar onde colocar.

ESCREVA LIVREMENTE

Toque no lápis e comece a escrever. Não é preciso criar nenhuma conta. No primeiro uso, escolha um modelo que combine com você, seja para a vida pessoal, os estudos, o trabalho ou seus projetos. Ou comece com uma página em branco. Suas notas são salvas automaticamente.

ORGANIZE DO SEU JEITO

Reúna suas notas e tarefas em pastas para manter tudo em ordem. As tarefas em andamento ficam sempre no topo de cada pasta, seguidas das suas notas.

DA IDEIA À AÇÃO

Crie uma tarefa em instantes. Adicione um vencimento, uma prioridade, um lembrete que funciona sem conexão e uma repetição. Veja as tarefas com data em um calendário, junto com seus eventos se você permitir.

ENCONTRE O QUE PROCURA

A busca percorre na hora os títulos e o conteúdo das suas notas e tarefas, mesmo sem conexão. Ela reconhece as palavras sem se importar com acentos ou maiúsculas.

LEVE TUDO COM VOCÊ

Seus dados ficam no seu iPhone e estão disponíveis mesmo sem internet. Ative o iCloud para ter suas notas nos outros iPhones. Se você editar a mesma nota em dois iPhones antes da sincronização, o Minglezy guarda as duas versões.

SEUS DADOS FICAM PRIVADOS

O texto das suas notas e tarefas é criptografado de ponta a ponta no seu espaço privado do iCloud. Só você pode lê-lo, nem mesmo nós.

Você pode exportar suas notas em Markdown com as imagens e suas tarefas em CSV. Também pode exportar uma nota avulsa em PDF.

TODOS OS RECURSOS

- Notas com títulos, listas, caixas de seleção, tabelas, fotos, desenhos, áudios, PDFs e links.
- Tarefas com vencimentos, prioridades, lembretes e repetições.
- Calendário de tarefas e integração opcional dos seus eventos.
- Pastas, notas fixadas e Apagados Recentemente com 30 dias de retenção.
- Busca instantânea em notas e tarefas.
- Sincronização com o iCloud sem conta do Minglezy.
- Exportação em Markdown, CSV e PDF.
- 15 idiomas, modo escuro e texto maior.

GRÁTIS, SEM CONCESSÕES

O Minglezy é grátis, sem anúncios e sem limite de notas. A sincronização com o iCloud e a exportação continuam grátis, mesmo sem assinatura.

MINGLEZY PLUS

Quer ir além? O Minglezy Plus libera recursos avançados para uma organização ainda melhor.

- Notas bloqueadas, com apenas o título disponível na busca.
- Pastas inteligentes.
- Busca dentro de imagens e PDFs.
- Vários lembretes por tarefa.
- Listas inteligentes de tarefas.
- Blocos de tempo.
- Repetições personalizadas.
- Cálculos integrados.
- Gráficos.
- Transcrição de áudio.

Escolha uma assinatura mensal ou anual. A App Store mostra os preços na sua moeda local. A assinatura é renovada automaticamente e pode ser gerenciada ou cancelada nos ajustes da sua conta Apple.

Mesmo depois do fim da assinatura, o que você criou com o Plus continua disponível.

POLÍTICA DE PRIVACIDADE

https://minglezy.pages.dev/pt-br/

TERMOS DE USO (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Portuguese (Portugal) (`pt-PT`)

**Texte promotionnel** (156 sur 170)

```
Escreve primeiro, organiza depois. Notas, tarefas e calendário num espaço sereno que funciona sem ligação, sincroniza com o iCloud e não pede nenhuma conta.
```

**Mots-clés** (95 sur 100)

```
agenda,lembretes,lista,bloco,organizador,diário,markdown,icloud,estudante,digitalizar,planeador
```

**Description** (3084 sur 4 000)

```
O Minglezy é o sítio onde guardas as tuas ideias, notas e tarefas. Tudo no mesmo lugar, sem teres de pensar onde as arrumar.

ESCREVE LIVREMENTE

Toca no lápis e começa a escrever. Não precisas de criar nenhuma conta. No primeiro arranque, escolhe um modelo que se ajuste a ti, seja para a vida pessoal, os estudos, o trabalho ou os teus projetos. Ou começa com uma página em branco. As tuas notas são guardadas automaticamente.

ORGANIZA À TUA MANEIRA

Junta as tuas notas e tarefas em pastas para manteres tudo em ordem. As tarefas em curso ficam sempre no topo de cada pasta, seguidas das tuas notas.

DA IDEIA À AÇÃO

Cria uma tarefa num instante. Adiciona um prazo, uma prioridade, um lembrete que funciona sem ligação e uma repetição. Encontra as tarefas com data num calendário, ao lado dos teus eventos se o permitires.

ENCONTRA O QUE PROCURAS

A pesquisa percorre de imediato os títulos e o conteúdo das tuas notas e tarefas, mesmo sem ligação. Reconhece as palavras sem ter em conta os acentos nem as maiúsculas.

LEVA TUDO CONTIGO

Os teus dados ficam no teu iPhone e estão disponíveis mesmo sem rede. Ativa o iCloud para teres as notas nos teus outros iPhone. Se editares a mesma nota em dois iPhone antes de se sincronizarem, o Minglezy guarda as duas versões.

OS TEUS DADOS FICAM PRIVADOS

O texto das tuas notas e tarefas está cifrado de ponta a ponta no teu espaço privado do iCloud. Só tu o podes ler, nem nós.

Podes exportar as notas em Markdown com as respetivas imagens e as tarefas em CSV. Podes ainda exportar uma nota individual em PDF.

TODAS AS FUNCIONALIDADES

- Notas com títulos, listas, caixas de verificação, tabelas, fotografias, desenhos, áudios, PDF e ligações.
- Tarefas com prazos, prioridades, lembretes e repetições.
- Calendário de tarefas e integração opcional dos teus eventos.
- Pastas, notas afixadas e Apagados recentemente com conservação durante 30 dias.
- Pesquisa instantânea em notas e tarefas.
- Sincronização iCloud sem conta Minglezy.
- Exportação em Markdown, CSV e PDF.
- 15 idiomas, modo escuro e texto maior.

GRÁTIS, SEM COMPROMISSOS

O Minglezy é grátis, sem publicidade e sem limite de notas. A sincronização iCloud e a exportação continuam grátis, mesmo sem subscrição.

MINGLEZY PLUS

Queres ir mais longe? O Minglezy Plus desbloqueia funcionalidades avançadas para uma organização ainda melhor.

- Notas bloqueadas, com apenas o título disponível na pesquisa.
- Pastas inteligentes.
- Pesquisa em imagens e PDF.
- Vários lembretes por tarefa.
- Listas inteligentes de tarefas.
- Blocos de tempo.
- Repetições personalizadas.
- Cálculos integrados.
- Gráficos.
- Transcrição de áudio.

Escolhe uma subscrição mensal ou anual. A App Store apresenta os preços na tua moeda local. A subscrição renova automaticamente e pode ser gerida ou cancelada nas definições da tua conta Apple.

Mesmo depois de terminar a subscrição, o que criaste com o Plus continua disponível.

POLÍTICA DE PRIVACIDADE

https://minglezy.pages.dev/pt-pt/

TERMOS DE UTILIZAÇÃO (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Russian (`ru`)

**Texte promotionnel** (166 sur 170)

```
Сначала пишите, потом упорядочивайте. Заметки, задачи и календарь в спокойном месте, которое работает без сети, синхронизируется с iCloud и не требует учетной записи.
```

**Mots-clés** (98 sur 100)

```
календарь,напоминания,список,блокнот,планировщик,дневник,markdown,icloud,сканер,студент,органайзер
```

**Description** (2941 sur 4 000)

```
В Minglezy вы собираете свои идеи, заметки и задачи. Все в одном месте, и не нужно думать, куда что положить.

ПИШИТЕ СВОБОДНО

Нажмите на карандаш и начинайте писать. Создавать учетную запись не нужно. При первом запуске выберите шаблон под свои задачи, будь то личная жизнь, учеба, работа или проекты. Или начните с чистой страницы. Заметки сохраняются автоматически.

ОРГАНИЗУЙТЕ ПО-СВОЕМУ

Собирайте заметки и задачи в папки, чтобы идеи оставались в порядке. Текущие задачи всегда стоят вверху каждой папки, а за ними идут заметки.

ОТ ИДЕИ К ДЕЙСТВИЮ

Создайте задачу за секунду. Добавьте срок, приоритет, напоминание, которое работает без сети, и повтор. Задачи со сроками собраны в календаре, рядом с вашими событиями, если вы разрешите доступ.

НАХОДИТЕ НУЖНОЕ

Поиск мгновенно просматривает названия и содержимое заметок и задач, даже без сети. Он находит слова без учета регистра и диакритических знаков.

ВСЕГДА С ВАМИ

Ваши данные хранятся на iPhone и доступны даже без сети. Включите iCloud, чтобы видеть заметки на других iPhone. Если вы измените одну и ту же заметку на двух iPhone до синхронизации, Minglezy сохранит обе версии.

ВАШИ ДАННЫЕ ОСТАЮТСЯ ЛИЧНЫМИ

Текст заметок и задач защищен сквозным шифрованием в вашем личном пространстве iCloud. Прочитать его можете только вы, даже мы не можем.

Заметки можно экспортировать в Markdown вместе с изображениями, а задачи в CSV. Отдельную заметку можно также экспортировать в PDF.

ВСЕ ВОЗМОЖНОСТИ

- Заметки с заголовками, списками, флажками, таблицами, фото, рисунками, аудио, PDF и ссылками.
- Задачи со сроками, приоритетами, напоминаниями и повторами.
- Календарь задач и ваши события по желанию.
- Папки, закрепленные заметки и раздел «Недавно удаленные» с хранением 30 дней.
- Мгновенный поиск по заметкам и задачам.
- Синхронизация через iCloud без учетной записи Minglezy.
- Экспорт в Markdown, CSV и PDF.
- 15 языков, темный режим и крупный текст.

БЕСПЛАТНО И БЕЗ КОМПРОМИССОВ

Minglezy бесплатное приложение, без рекламы и без ограничения на число заметок. Синхронизация через iCloud и экспорт тоже бесплатны, даже без подписки.

MINGLEZY PLUS

Хотите большего? Minglezy Plus открывает расширенные возможности для еще более удобной организации.

- Заблокированные заметки, в поиске доступен только заголовок.
- Смарт-папки.
- Поиск по изображениям и PDF.
- Несколько напоминаний для одной задачи.
- Умные списки задач.
- Временные блоки.
- Произвольные повторы.
- Встроенные вычисления.
- Графики.
- Расшифровка аудио.

Выберите подписку на месяц или на год. Цены показываются в App Store в вашей местной валюте. Подписка продлевается автоматически, и ею можно управлять или отменить ее в настройках вашей учетной записи Apple.

Даже после окончания подписки все, что вы создали в Plus, остается доступным.

ПОЛИТИКА КОНФИДЕНЦИАЛЬНОСТИ

https://minglezy.pages.dev/ru/

УСЛОВИЯ ИСПОЛЬЗОВАНИЯ (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Japanese (`ja`)

**Texte promotionnel** (71 sur 170)

```
まず書いて、あとで整理。メモ、タスク、カレンダーを、静かに使えるひとつの場所に。オフラインで使え、iCloudで同期し、アカウントは不要です。
```

**Mots-clés** (84 sur 100)

```
リマインダー,スケジュール,手帳,ToDo,チェックリスト,日記,ジャーナル,Markdown,iCloud,スキャン,学生,プランナー,整理,文字起こし,メモ帳,予定
```

**Description** (1502 sur 4 000)

```
Minglezyは、アイデアやメモ、タスクを書きとめる場所です。すべてがひとつにまとまるので、どこにしまうか迷う必要はありません。

自由に書く

鉛筆アイコンをタップするだけで書きはじめられます。アカウントは必要ありません。最初の起動時に、プライベート、勉強、仕事、プロジェクトなど、目的に合ったテンプレートを選べます。白紙から始めることもできます。メモは自動的に保存されます。

思いのままに整理

メモとタスクをフォルダにまとめて、アイデアをすっきり整理できます。未完了のタスクは各フォルダの上部に常に表示され、その下にメモが並びます。

アイデアを行動に

タスクをすぐに作成できます。期限、優先度、オフラインでも届く通知、繰り返しを設定できます。日付のあるタスクはカレンダーで確認でき、許可すれば予定も一緒に表示されます。

探しているものがすぐ見つかる

メモとタスクのタイトルと内容を、オフラインでもすばやく検索できます。アクセント記号や大文字・小文字の違いは区別されません。

すべてを持ち歩く

データはiPhoneに保存され、ネットワークがなくても使えます。iCloudをオンにすると、ほかのiPhoneでもメモを利用できます。同期前に2台のiPhoneで同じメモを編集した場合は、Minglezyが両方のバージョンを残します。

データはプライベートなまま

メモとタスクのテキストは、あなたのプライベートなiCloud領域でエンドツーエンド暗号化されます。読めるのはあなただけで、開発者も読むことはできません。

メモは画像つきのMarkdownで、タスクはCSVで書き出せます。個別のメモをPDFで書き出すこともできます。

すべての機能

- 見出し、リスト、チェックボックス、表、写真、手描き、音声、PDF、リンクを使えるメモ。
- 期限、優先度、通知、繰り返しを設定できるタスク。
- タスクのカレンダーと、任意で予定の表示。
- フォルダ、ピンで固定したメモ、30日間保管される「最近削除した項目」。
- メモとタスクの即時検索。
- Minglezyアカウント不要のiCloud同期。
- Markdown、CSV、PDFへの書き出し。
- 15言語、ダークモード、大きな文字に対応。

無料で、妥協なし

Minglezyは無料で、広告はなく、メモの数にも制限はありません。iCloud同期と書き出しも、サブスクリプションなしで無料で使えます。

MINGLEZY PLUS

もっと活用したい方へ。Minglezy Plusでは、さらに高度な整理ができる機能が使えます。

- タイトルだけ検索できるロック付きメモ。
- スマートフォルダ。
- 画像とPDFの中の検索。
- 1つのタスクに複数の通知。
- スマートなタスクリスト。
- タイムブロック。
- カスタムの繰り返し。
- 計算機能。
- グラフ。
- 音声の文字起こし。

月額または年額のサブスクリプションを選べます。価格はApp Storeにお住まいの地域の通貨で表示されます。サブスクリプションは自動更新され、Appleアカウントの設定から管理やキャンセルができます。

サブスクリプションが終了しても、Plusで作成した内容はそのまま使えます。

プライバシーポリシー

https://minglezy.pages.dev/ja/

利用規約 (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Korean (`ko`)

**Texte promotionnel** (76 sur 170)

```
먼저 쓰고 나중에 정리하세요. 메모, 할 일, 캘린더를 한곳에서. 오프라인에서도 작동하고 iCloud로 동기화되며 계정이 필요 없습니다.
```

**Mots-clés** (70 sur 100)

```
알림,일정,플래너,체크리스트,일기,다이어리,Markdown,iCloud,스캔,학생,노트,정리,받아쓰기,투두,스케줄,메모장,기록
```

**Description** (1607 sur 4 000)

```
Minglezy는 아이디어와 메모, 할 일을 담아 두는 곳입니다. 모든 것이 한곳에 모이니 어디에 둘지 고민할 필요가 없습니다.

자유롭게 쓰세요

연필 아이콘을 탭하고 바로 쓰기 시작하세요. 계정을 만들 필요가 없습니다. 처음 실행하면 개인 생활, 공부, 업무, 프로젝트 등 필요에 맞는 템플릿을 고를 수 있습니다. 빈 페이지로 시작해도 됩니다. 메모는 자동으로 저장됩니다.

나만의 방식으로 정리

메모와 할 일을 폴더로 묶어 아이디어를 깔끔하게 정리하세요. 진행 중인 할 일은 각 폴더 맨 위에 항상 표시되고 그 아래에 메모가 이어집니다.

아이디어를 행동으로

할 일을 순식간에 만드세요. 마감일, 우선순위, 오프라인에서도 작동하는 알림, 반복을 추가할 수 있습니다. 날짜가 있는 할 일은 캘린더에서 볼 수 있고, 허용하면 일정도 함께 표시됩니다.

필요한 것을 바로 찾기

메모와 할 일의 제목과 내용을 오프라인에서도 즉시 검색합니다. 악센트나 대소문자와 관계없이 단어를 찾아 줍니다.

모든 것을 가지고 다니세요

데이터는 iPhone에 저장되며 네트워크가 없어도 사용할 수 있습니다. iCloud를 켜면 다른 iPhone에서도 메모를 볼 수 있습니다. 동기화되기 전에 두 iPhone에서 같은 메모를 수정하면 Minglezy가 두 버전을 모두 보관합니다.

내 데이터는 비공개로

메모와 할 일의 텍스트는 개인 iCloud 공간에서 종단 간 암호화됩니다. 읽을 수 있는 사람은 나뿐이며 저희도 읽을 수 없습니다.

메모는 이미지와 함께 Markdown으로, 할 일은 CSV로 내보낼 수 있습니다. 메모 한 개를 PDF로 내보낼 수도 있습니다.

모든 기능

- 제목, 목록, 체크박스, 표, 사진, 그림, 오디오, PDF, 링크를 넣을 수 있는 메모.
- 마감일, 우선순위, 알림, 반복을 설정하는 할 일.
- 할 일 캘린더와 선택 사항인 일정 연동.
- 폴더, 고정한 메모, 30일간 보관되는 최근 삭제된 항목.
- 메모와 할 일 즉시 검색.
- Minglezy 계정 없이 iCloud 동기화.
- Markdown, CSV, PDF로 내보내기.
- 15개 언어, 다크 모드, 큰 글자 지원.

무료, 타협 없이

Minglezy는 무료이며 광고가 없고 메모 개수 제한도 없습니다. iCloud 동기화와 내보내기도 구독 없이 무료입니다.

MINGLEZY PLUS

더 활용하고 싶으신가요? Minglezy Plus는 더 체계적인 정리를 위한 고급 기능을 열어 줍니다.

- 제목만 검색되는 잠긴 메모.
- 스마트 폴더.
- 이미지와 PDF 안 검색.
- 할 일마다 여러 개의 알림.
- 스마트 할 일 목록.
- 시간 블록.
- 사용자화 반복.
- 내장 계산.
- 그래프.
- 오디오 받아쓰기.

월간 또는 연간 구독을 선택하세요. 가격은 App Store에서 현지 통화로 표시됩니다. 구독은 자동으로 갱신되며 Apple 계정 설정에서 관리하거나 취소할 수 있습니다.

구독이 끝난 뒤에도 Plus로 만든 내용은 계속 사용할 수 있습니다.

개인정보 처리방침

https://minglezy.pages.dev/ko/

이용약관 (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Hindi (`hi`)

**Texte promotionnel** (147 sur 170)

```
पहले लिखें, बाद में व्यवस्थित करें। नोट्स, कार्य और कैलेंडर एक शांत जगह पर, जो इंटरनेट के बिना चलती है, iCloud से सिंक होती है और खाता नहीं माँगती।
```

**Mots-clés** (90 sur 100)

```
कैलेंडर,रिमाइंडर,टू-डू,सूची,डायरी,प्लानर,आयोजक,markdown,icloud,स्कैनर,छात्र,चेकलिस्ट,जर्नल
```

**Description** (2882 sur 4 000)

```
Minglezy वह जगह है जहाँ आप अपने विचार, नोट्स और कार्य रखते हैं। सब कुछ एक ही जगह, बिना यह सोचे कि क्या कहाँ रखना है।

खुलकर लिखें

पेंसिल पर टैप करें और लिखना शुरू करें। कोई खाता बनाने की ज़रूरत नहीं है। पहली बार खोलने पर अपनी ज़रूरत के हिसाब से टेम्पलेट चुनें, चाहे वह निजी जीवन, पढ़ाई, काम या आपके प्रोजेक्ट के लिए हो। या खाली पन्ने से शुरू करें। आपके नोट्स अपने आप सेव हो जाते हैं।

अपने तरीके से व्यवस्थित करें

अपने नोट्स और कार्यों को फ़ोल्डर में रखें ताकि विचार सुव्यवस्थित रहें। चल रहे कार्य हर फ़ोल्डर में सबसे ऊपर रहते हैं और उनके नीचे आपके नोट्स आते हैं।

विचार से काम तक

कुछ ही पल में कार्य बनाएँ। नियत तिथि, प्राथमिकता, बिना इंटरनेट के भी काम करने वाला रिमाइंडर और दोहराव जोड़ें। तारीख वाले कार्य कैलेंडर में देखें, और अनुमति देने पर अपने इवेंट भी साथ में देखें।

जो चाहिए, तुरंत खोजें

खोज आपके नोट्स और कार्यों के शीर्षक और सामग्री को तुरंत खंगालती है, इंटरनेट के बिना भी। यह शब्दों को एक्सेंट और अपरकेस-लोअरकेस के फ़र्क के बिना पहचानती है।

सब कुछ अपने साथ रखें

आपका डेटा आपके iPhone पर रहता है और नेटवर्क के बिना भी उपलब्ध रहता है। अपने दूसरे iPhone पर भी नोट्स पाने के लिए iCloud चालू करें। अगर आप एक ही नोट को सिंक होने से पहले दो iPhone पर बदलते हैं, तो Minglezy दोनों वर्शन रखता है।

आपका डेटा निजी रहता है

आपके नोट्स और कार्यों का टेक्स्ट आपके निजी iCloud स्पेस में एंड-टू-एंड एन्क्रिप्टेड रहता है। इसे सिर्फ़ आप पढ़ सकते हैं, हम भी नहीं।

आप नोट्स को उनकी इमेज के साथ Markdown में और कार्यों को CSV में एक्सपोर्ट कर सकते हैं। किसी एक नोट को PDF में भी एक्सपोर्ट किया जा सकता है।

सभी सुविधाएँ

- शीर्षक, सूचियाँ, चेकबॉक्स, टेबल, फ़ोटो, ड्रॉइंग, ऑडियो, PDF और लिंक वाले नोट्स।
- नियत तिथि, प्राथमिकता, रिमाइंडर और दोहराव वाले कार्य।
- कार्यों का कैलेंडर और आपके इवेंट का वैकल्पिक एकीकरण।
- फ़ोल्डर, पिन किए गए नोट्स और 30 दिन तक रखे जाने वाले «हाल ही में डिलीट किए गए»।
- नोट्स और कार्यों में तुरंत खोज।
- Minglezy खाते के बिना iCloud सिंक।
- Markdown, CSV और PDF में एक्सपोर्ट।
- 15 भाषाएँ, डार्क मोड और बड़ा टेक्स्ट।

मुफ़्त, बिना समझौते के

Minglezy मुफ़्त है, इसमें कोई विज्ञापन नहीं है और नोट्स की कोई सीमा नहीं है। iCloud सिंक और एक्सपोर्ट भी बिना सब्सक्रिप्शन के मुफ़्त रहते हैं।

MINGLEZY PLUS

और आगे जाना चाहते हैं? Minglezy Plus बेहतर व्यवस्था के लिए उन्नत सुविधाएँ खोलता है।

- लॉक किए गए नोट्स, जिनमें खोज में सिर्फ़ शीर्षक दिखता है।
- स्मार्ट फ़ोल्डर।
- इमेज और PDF के अंदर खोज।
- हर कार्य के लिए कई रिमाइंडर।
- कार्यों की स्मार्ट सूचियाँ।
- टाइम ब्लॉक।
- कस्टम दोहराव।
- इन-बिल्ट गणना।
- ग्राफ़।
- ऑडियो ट्रांसक्रिप्शन।

मासिक या वार्षिक सब्सक्रिप्शन चुनें। कीमतें App Store में आपकी स्थानीय मुद्रा में दिखाई जाती हैं। सब्सक्रिप्शन अपने आप रिन्यू होता है और आपके Apple खाते की सेटिंग्ज़ में उसे मैनेज या रद्द किया जा सकता है।

सब्सक्रिप्शन खत्म होने के बाद भी Plus से बनाई गई आपकी सामग्री उपलब्ध रहती है।

गोपनीयता नीति

https://minglezy.pages.dev/hi/

उपयोग की शर्तें (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Chinese (Simplified) (`zh-Hans`)

**Texte promotionnel** (49 sur 170)

```
先写下来，再慢慢整理。笔记、任务和日历集于一处，离线可用，通过 iCloud 同步，无需创建账户。
```

**Mots-clés** (62 sur 100)

```
日程,待办,清单,记事本,备忘,规划,日记,markdown,icloud,扫描,学生,转写,整理,提醒事项,时间管理,计划
```

**Description** (1178 sur 4 000)

```
Minglezy 是你记录想法、笔记和任务的地方。一切都在同一处，无需费心考虑放在哪里。

自由书写

轻点铅笔图标就能开始书写，无需创建账户。首次打开时，可以选择适合自己的模板，无论是个人生活、学习、工作还是项目。也可以从空白页开始。笔记会自动保存。

按你的方式整理

用文件夹归类笔记和任务，让想法井井有条。进行中的任务始终显示在每个文件夹顶部，其后是笔记。

让想法变成行动

瞬间创建任务。可以添加截止日期、优先级、离线也能触发的提醒，以及重复。带日期的任务会显示在日历中，如果你允许，还会与日历事件并排显示。

快速找到所需内容

搜索会即时查找笔记和任务的标题与内容，离线时同样可用。搜索时不区分重音符号和大小写。

随身携带一切

数据保存在你的 iPhone 上，没有网络也能使用。开启 iCloud，就能在其他 iPhone 上使用笔记。如果在两台 iPhone 同步之前编辑了同一条笔记，Minglezy 会保留两个版本。

你的数据保持私密

笔记和任务的文本在你的私人 iCloud 空间中经过端到端加密，只有你能读取，连我们也不能。

笔记可连同图片导出为 Markdown，任务可导出为 CSV。单条笔记也可以导出为 PDF。

全部功能

- 笔记支持标题、列表、复选框、表格、照片、绘图、音频、PDF 和链接。
- 任务支持截止日期、优先级、提醒和重复。
- 任务日历，并可选择显示你的日历事件。
- 文件夹、置顶笔记，以及保留 30 天的“最近删除”。
- 笔记和任务即时搜索。
- 无需 Minglezy 账户的 iCloud 同步。
- 导出为 Markdown、CSV 和 PDF。
- 支持 15 种语言、深色模式和更大的文字。

免费，毫不妥协

Minglezy 免费，没有广告，笔记数量也不受限制。iCloud 同步和导出同样免费，无需订阅。

MINGLEZY PLUS

想要更进一步？Minglezy Plus 解锁高级功能，让整理更得心应手。

- 锁定笔记，搜索中只显示标题。
- 智能文件夹。
- 搜索图片和 PDF 中的内容。
- 每个任务可设置多个提醒。
- 智能任务列表。
- 时间块。
- 自定义重复。
- 内置计算。
- 图表。
- 音频转写。

可选择按月或按年订阅。价格会在 App Store 中以你所在地区的货币显示。订阅会自动续期，你可以在 Apple 账户设置中管理或取消。

订阅结束后，你用 Plus 创建的内容依然可用。

隐私政策

https://minglezy.pages.dev/zh-hans/

使用条款 (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Chinese (Traditional) (`zh-Hant`)

**Texte promotionnel** (51 sur 170)

```
先寫下來，再慢慢整理。筆記、任務和行事曆集於一處，離線可用，透過 iCloud 同步，不需要建立帳號。
```

**Mots-clés** (62 sur 100)

```
行程,待辦,清單,記事本,備忘,規劃,日記,markdown,icloud,掃描,學生,轉寫,整理,提醒事項,時間管理,計畫
```

**Description** (1199 sur 4 000)

```
Minglezy 是你記錄想法、筆記和任務的地方。一切都在同一處，不必煩惱要放在哪裡。

自由書寫

輕點鉛筆圖示就能開始書寫，不需要建立帳號。第一次開啟時，可以選擇適合自己的範本，不論是個人生活、學習、工作或專案。也可以從空白頁開始。筆記會自動儲存。

照你的方式整理

用資料夾整理筆記和任務，讓想法井然有序。進行中的任務一律顯示在每個資料夾最上方，其後才是筆記。

讓想法化為行動

馬上建立任務。可以加入截止日期、優先順序、離線也能觸發的提醒，以及重複。有日期的任務會顯示在行事曆中，如果你允許，也會並列你的行事曆事件。

快速找到需要的內容

搜尋會立即查找筆記與任務的標題和內容，離線時一樣可用。搜尋時不分重音符號和大小寫。

隨身帶著一切

資料保存在你的 iPhone 上，沒有網路也能使用。開啟 iCloud 後，就能在其他 iPhone 上使用筆記。如果在兩部 iPhone 同步之前編輯了同一則筆記，Minglezy 會保留兩個版本。

你的資料保持私密

筆記與任務的文字在你的私人 iCloud 空間中經過端對端加密，只有你能讀取，連我們也不行。

筆記可連同圖片輸出為 Markdown，任務可輸出為 CSV。單則筆記也能輸出為 PDF。

所有功能

- 筆記支援標題、清單、核取方塊、表格、照片、繪圖、錄音、PDF 和連結。
- 任務支援截止日期、優先順序、提醒和重複。
- 任務行事曆，並可選擇顯示你的行事曆事件。
- 資料夾、釘選的筆記，以及保留 30 天的「最近刪除」。
- 筆記和任務的即時搜尋。
- 不需要 Minglezy 帳號的 iCloud 同步。
- 輸出為 Markdown、CSV 和 PDF。
- 支援 15 種語言、深色模式和更大的文字。

免費，毫不妥協

Minglezy 免費，沒有廣告，筆記數量也沒有限制。iCloud 同步和輸出同樣免費，不需要訂閱。

MINGLEZY PLUS

想要更進一步嗎？Minglezy Plus 解鎖進階功能，讓整理更得心應手。

- 鎖定的筆記，搜尋時只會顯示標題。
- 智慧型資料夾。
- 搜尋圖片和 PDF 中的內容。
- 每項任務可設定多個提醒。
- 智慧型任務清單。
- 時間區塊。
- 自訂重複。
- 內建計算。
- 圖表。
- 錄音轉寫。

可選擇按月或按年訂閱。價格會以你所在地區的貨幣顯示在 App Store 中。訂閱會自動續訂，你可以在 Apple 帳號設定中管理或取消。

訂閱結束後，你用 Plus 建立的內容依然可以使用。

隱私權政策

https://minglezy.pages.dev/zh-hant/

使用條款 (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## Nouveautés de la version 1.0.1 dans les quinze langues

Texte de référence du champ « Nouveautés de cette version » (4 000 caractères au plus). Il documente les quatre corrections visibles de la version 1.0.1 : les tâches qui se répètent dans Terminées (D178), le glisser sur « Ajouter une tâche » (D179), « x » pour multiplier et le CSV selon la région (D180). Même ton et mêmes règles de ponctuation que les descriptions (D6, D140). Les traductions viennent de Jeff.

### Français (`fr`)

```
Cette mise à jour apporte des améliorations et des finitions.

- Les tâches qui se répètent apparaissent maintenant dans Terminées quand tu les termines.
- Glisser une tâche sur Ajouter une tâche la range en dernière.
- Tu peux écrire x pour multiplier dans tes calculs, par exemple 12 x 3 =.
- L'export CSV de tes tâches s'ouvre mieux dans Excel et Numbers.

Merci d'utiliser Minglezy.
```

### English (U.S.) (`en-US`)

```
This update brings improvements and finishing touches.

- Repeating tasks now show up in Completed when you finish them.
- Dragging a task onto Add Task puts it last.
- You can type x to multiply in your calculations, for example 12 x 3 =.
- The CSV export of your tasks opens better in Excel and Numbers.

Thank you for using Minglezy.
```

### English (U.K.) (`en-GB`)

```
This update brings improvements and finishing touches.

- Repeating tasks now show up in Completed when you finish them.
- Dragging a task onto Add Task puts it last.
- You can type x to multiply in your calculations, for example 12 x 3 =.
- The CSV export of your tasks opens better in Excel and Numbers.

Thank you for using Minglezy.
```

### German (`de`)

```
Dieses Update bringt Verbesserungen und den letzten Feinschliff.

- Wiederkehrende Aufgaben erscheinen jetzt unter Erledigt, sobald du sie abhakst.
- Wenn du eine Aufgabe auf Aufgabe hinzufügen ziehst, landet sie ganz unten.
- In Berechnungen kannst du x zum Multiplizieren schreiben, zum Beispiel 12 x 3 =.
- Der CSV Export deiner Aufgaben öffnet sich besser in Excel und Numbers.

Danke, dass du Minglezy nutzt.
```

### Spanish (Spain) (`es`)

```
Esta actualización trae mejoras y pequeños retoques.

- Las tareas que se repiten aparecen en Completadas cuando las terminas.
- Si arrastras una tarea sobre Añadir tarea, pasa a ser la última.
- Puedes escribir x para multiplicar en tus cálculos, por ejemplo 12 x 3 =.
- La exportación CSV de tus tareas se abre mejor en Excel y Numbers.

Gracias por usar Minglezy.
```

### Spanish (Mexico) (`es-419`)

```
Esta actualización trae mejoras y pequeños ajustes.

- Las tareas que se repiten aparecen en Completadas cuando las terminas.
- Si arrastras una tarea sobre Agregar tarea, queda al final.
- Puedes escribir x para multiplicar en tus cálculos, por ejemplo 12 x 3 =.
- La exportación en CSV de tus tareas se abre mejor en Excel y Numbers.

Gracias por usar Minglezy.
```

### Italian (`it`)

```
Questo aggiornamento porta miglioramenti e piccoli ritocchi.

- Le attività ripetute compaiono in Completate quando le termini.
- Se trascini un'attività su Aggiungi attività, finisce per ultima.
- Puoi scrivere x per moltiplicare nei tuoi calcoli, ad esempio 12 x 3 =.
- L'esportazione CSV delle tue attività si apre meglio in Excel e Numbers.

Grazie per usare Minglezy.
```

### Portuguese (Brazil) (`pt-BR`)

```
Esta atualização traz melhorias e pequenos ajustes.

- As tarefas que se repetem aparecem em Concluídas quando você as conclui.
- Ao arrastar uma tarefa para Adicionar tarefa, ela vai para o fim da lista.
- Você pode escrever x para multiplicar nos seus cálculos, por exemplo 12 x 3 =.
- A exportação CSV das suas tarefas abre melhor no Excel e no Numbers.

Obrigado por usar o Minglezy.
```

### Portuguese (Portugal) (`pt-PT`)

```
Esta atualização traz melhorias e pequenos retoques.

- As tarefas que se repetem aparecem em Concluídas quando as concluis.
- Ao arrastares uma tarefa para Adicionar tarefa, ela fica em último lugar.
- Podes escrever x para multiplicar nos teus cálculos, por exemplo 12 x 3 =.
- A exportação CSV das tuas tarefas abre melhor no Excel e no Numbers.

Obrigado por usares o Minglezy.
```

### Russian (`ru`)

```
В этом обновлении есть улучшения и небольшие доработки.

- Повторяющиеся задачи теперь появляются в разделе Выполненные, когда вы их завершаете.
- Если перетащить задачу на строку Добавить задачу, она встанет последней.
- В вычислениях можно писать x для умножения, например 12 x 3 =.
- CSV экспорт ваших задач лучше открывается в Excel и Numbers.

Спасибо, что пользуетесь Minglezy.
```

### Japanese (`ja`)

```
このアップデートでは、改善と細かな調整を行いました。

- 繰り返しのタスクを完了すると、「完了」に表示されるようになりました。
- タスクを「タスクを追加」の行にドラッグすると、一番最後に並びます。
- 計算では x を使って掛け算ができます。たとえば 12 x 3 = です。
- タスクのCSV書き出しが、ExcelとNumbersでより開きやすくなりました。

Minglezyをご利用いただきありがとうございます。
```

### Korean (`ko`)

```
이번 업데이트에는 개선 사항과 세부적인 다듬기가 담겼습니다.

- 반복되는 할 일을 끝내면 이제 완료됨에 표시됩니다.
- 할 일을 할 일 추가 줄로 끌어다 놓으면 맨 마지막에 놓입니다.
- 계산에서 x를 곱하기로 쓸 수 있습니다. 예를 들어 12 x 3 = 입니다.
- 할 일의 CSV 내보내기가 Excel과 Numbers에서 더 잘 열립니다.

Minglezy를 사용해 주셔서 감사합니다.
```

### Hindi (`hi`)

```
इस अपडेट में कई सुधार और छोटे बदलाव हैं।

- दोहराए जाने वाले कार्य पूरे करने पर अब पूरे हुए में दिखते हैं।
- किसी कार्य को कार्य जोड़ें वाली पंक्ति पर खींचने से वह सबसे आख़िर में आ जाता है।
- गणनाओं में गुणा के लिए x लिख सकते हैं, जैसे 12 x 3 =।
- आपके कार्यों का CSV निर्यात अब Excel और Numbers में बेहतर खुलता है।

Minglezy इस्तेमाल करने के लिए धन्यवाद।
```

### Chinese (Simplified) (`zh-Hans`)

```
此次更新带来了一些改进和细节优化。

- 重复任务完成后，会显示在“已完成”中。
- 把任务拖到“添加任务”这一行，它会排在最后。
- 计算时可以用 x 表示乘号，例如 12 x 3 =。
- 任务的 CSV 导出文件在 Excel 和 Numbers 中打开得更好。

感谢你使用 Minglezy。
```

### Chinese (Traditional) (`zh-Hant`)

```
此次更新帶來了一些改進與細節調整。

- 重複的任務完成後，會顯示在「已完成」中。
- 把任務拖到「加入任務」這一列，它會排在最後。
- 計算時可以用 x 表示乘號，例如 12 x 3 =。
- 任務的 CSV 匯出檔在 Excel 和 Numbers 中開啟得更順暢。

感謝你使用 Minglezy。
```
