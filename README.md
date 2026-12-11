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

BluetoothKeepAlive afspiller en **stille lydstrøm** (1 sekunds stilhed i loop) på den lydenhed, der er valgt som standard. Fordi lydstrømmen aldrig lukker, bliver headsettet ved med at være forbundet — også i pauserne.

- Ingen driverændringer, ingen administratorrettigheder.
- Skærmen slukker stadig som normalt; kun lydstrømmen holdes åben.
- Virker med ethvert Bluetooth-headset, der har problemet.

## Sådan virker det

1. `BluetoothKeepAlive.ps1` starter `System.Media.SoundPlayer` med `silence.wav` (1 sekunds digital stilhed, 44,1 kHz stereo) i loop.
2. Et tray-ikon (blåt Bluetooth-symbol) vises ved uret. Højreklik giver:
   - **Status** — oppetid
   - **Aktiveret** — flueben; fjern det for at stoppe den stille lyd uden at lukke programmet
   - **Åbn log** — `keepalive.log` (start, aktiver/deaktiver, afslut og heartbeat én gang i timen)
   - **Åbn mappe**
   - **Afslut**
3. Ved login starter programmet automatisk via en genvej til BluetoothKeepAlive.exe (launcheren) i Startup-mappen.

## Installation

Kræver Windows 10/11 med Windows PowerShell 5.1 (standard).

Download `BluetoothKeepAlive-Setup.exe` fra [Releases](https://github.com/aundal/BluetoothKeepAlive/releases) og kør den. Installeren:

- kopierer filerne til `%LOCALAPPDATA%\BluetoothKeepAlive`,
- opretter en genvej i Start-menuen og (valgfrit) autostart ved login,
- installerer PowerShell-modulet `AudioDeviceCmdlets` (bruges til at sætte standardenheden),
- og starter programmet med det samme.

## Afinstallation

Slet exe'en, fjern genvejen BluetoothKeepAlive.lnk fra Startup-mappen, og slet evt. keepalive.log/preferred-devices.txt ved siden af exe'en. Stop programmet først via tray-ikonet → **Afslut**.

## Manuelt start/stop

- Start: dobbeltklik på BluetoothKeepAlive.exe, eller kør
  `powershell.exe -WindowStyle Hidden -STA -File BluetoothKeepAlive.ps1`
- Stop: højreklik på tray-ikonet → **Afslut** (eller fjern fluebenet ved **Aktiveret** for kun at stoppe lyden).

## Bemærkninger

- Programmet afspiller på den lydenhed, Windows har valgt som standard. Skift standardenhed i Windows' lydindstillinger, hvis du vil have den stille strøm på en anden enhed.
- Hvis headsettet stadig falder fra, så tjek loggen (`keepalive.log`) og Windows' lydlog for hændelse 65. Et næste skridt kan være at deaktivere *Hands-Free*-enheden på headsettet — men så mister du mikrofonen i headsettet.
- Loggen roterer automatisk ved 200 KB (`keepalive.log.old`).

## Licens

MIT — se [LICENSE](LICENSE).
