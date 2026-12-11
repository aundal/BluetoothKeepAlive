# BluetoothKeepAlive

Et lille Windows-værktøj, der forhindrer dit Bluetooth-headset i at koble fra, hver gang der er et splitsekund uden lyd.

## Problemet

Nogle Bluetooth-headsets (fx Sony WH-CH710N) kobler af, så snart lydstrømmen stopper — og bruger derefter ~30 sekunder på at forbinde igen. Det sker typisk, når:

- en video eller et spil holder pause,
- en notifikation slutter,
- eller der bare er et øjebliks stilhed mellem lyde.

I Windows' lydlog (`Microsoft-Windows-Audio/Operational`, hændelse 65) ses det som et mønster: headsettet går fra *aktiv* til *frakoblet* i samme sekund, som afspilningen stopper, og kommer først tilbage ~28 sekunder senere.

Strømstyring er som regel **ikke** årsagen: Bluetooth-adapterens strømbesparelse og USB selective suspend er ofte allerede slået fra, og strømplanen står på *Høj ydeevne*. Det er selve lukningen af lydstrømmen, der får headsettet til at koble af.

## Løsningen

BluetoothKeepAlive afspiller en **stille lydstrøm** (1 sample digital stilhed i loop, genereret i hukommelsen) på den lydenhed, der er valgt som standard. Fordi lydstrømmen aldrig lukker, bliver headsettet ved med at være forbundet — også i pauserne.

- Ingen driverændringer, ingen administratorrettigheder.
- Skærmen slukker stadig som normalt; kun lydstrømmen holdes åben.
- Virker med ethvert Bluetooth-headset, der har problemet.
- Én enkelt bærbar exe (24 KB) — ingen installation, ingen eksterne filer.

## Sådan virker det

1. `BluetoothKeepAlive.exe` starter `System.Media.SoundPlayer` med en genereret stilhed (1 sample, 44,1 kHz stereo) i loop. Både stilhed og ikon er indbygget i exe'en.
2. Et tray-ikon (blåt Bluetooth-symbol) vises ved uret. Højreklik giver:
   - **Status** — oppetid
   - **Aktiveret** — flueben; fjern det for at stoppe den stille lyd uden at lukke programmet
   - **Start automatisk** — flueben; styrer genvejen i Startup-mappen
   - **Foretræk enhed** — undermenu med alle afspilningsenheder (også offline). Klik tilføjer/fjerner en enhed i prioritetslisten; valgte enheder vises som `[1]`, `[2]` … Menuen bliver åben efter klik, så du kan vælge flere i træk.
   - **Åbn log** — `keepalive.log` (start, aktiver/deaktiver, afslut og heartbeat én gang i timen)
   - **Åbn mappe**
   - **Afslut**
3. **Prioritering:** Når en enhed forbinder/afbryder, reagerer programmet med det samme (via `IMMNotificationClient`, ingen polling) og sætter den højeste prioritet, der er aktiv, som Windows' standardafspilningsenhed. Falder den foretrukne enhed fra, falder den automatisk tilbage til næste prioritet.
4. **Første opstart:** Ved allerførste opstart aktiveres autostart automatisk. Det markeres med registry-værdien `HKCU\Software\BluetoothKeepAlive\AutostartInitialized = 1`, så det kun sker én gang — slår du autostart fra i menuen bagefter, bliver det respekteret.

## Installation

Kræver Windows 10/11. Download `BluetoothKeepAlive.exe` fra [Releases](https://github.com/aundal/BluetoothKeepAlive/releases) og dobbeltklik på den — ingen installation nødvendig.

Programmet opretter kun to filer ved siden af exe'en:

- `keepalive.log` — log (roterer automatisk ved 200 KB)
- `preferred-devices.txt` — din prioritetsliste for foretrukne enheder

Første gang programmet skal sætte en standardenhed, installerer det automatisk PowerShell-modulet `AudioDeviceCmdlets` (bruges til at sætte Windows' standardafspilningsenhed).

## Afinstallation

Stop programmet via tray-ikonet → **Afslut**, slet exe'en, fjern genvejen `BluetoothKeepAlive.lnk` fra Startup-mappen, og slet evt. `keepalive.log`/`preferred-devices.txt` ved siden af exe'en.

## Manuelt start/stop

- **Start:** dobbeltklik på `BluetoothKeepAlive.exe`.
- **Stop:** højreklik på tray-ikonet → **Afslut** (eller fjern fluebenet ved **Aktiveret** for kun at stoppe lyden).

## Bemærkninger

- Programmet afspiller på den lydenhed, Windows har valgt som standard. Brug **Foretræk enhed** i tray-menuen til at styre, hvilken enhed der foretrækkes.
- Hvis headsettet stadig falder fra, så tjek loggen (`keepalive.log`) og Windows' lydlog for hændelse 65. Et næste skridt kan være at deaktivere *Hands-Free*-enheden på headsettet — men så mister du mikrofonen i headsettet.
- Loggen roterer automatisk ved 200 KB (`keepalive.log.old`).

## Licens

MIT — se [LICENSE](LICENSE).
