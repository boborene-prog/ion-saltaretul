# Ion Saltaretul

Joc arcade retro 2D, făcut în Godot 4.8 (GDScript). Tot jocul e într-un singur script, `main.gd`. Grafica e desenată din cod, iar sunetele sunt generate din cod (fără fișiere externe).

Joacă online: https://boborene-prog.github.io/ion-saltaretul/

## Cum se joacă
Sari în sus printr-o gaură care trece deasupra ta și nu pășești pe găurile de sub picioare. Fiecare săritură deschide o gaură nouă pe un etaj ales la întâmplare. Ajungi pe etajul 8 ca să termini nivelul. Sunt 20 de niveluri.

| Tastă | Acțiune |
|---|---|
| `←` `→` sau `A` `D` | mers |
| `Space`, `↑` sau `W` | sărit |
| `Space` pe ecranul de start | începe jocul |
| `S` sau butonul SIMULARE | pornește / oprește autopilotul |
| `Esc` | ieșire |

## Reguli
- 8 vieți la început.
- Cazi printr-o gaură: cazi un etaj, în picioare, fără cost. Pierzi o viață doar când ajungi pe podeaua de jos.
- Sari fără gaură deasupra: te lovești de tavan și rămâi amețit o secundă (culcat, agitat). Nu cazi.
- De la nivelul 2 apar șerpi și extratereștri. Dacă te ating, pierzi o viață.
- Scor: 10 × etajul urcat, plus 100 × nivelul la sfârșitul fiecărui nivel.

## Ce conține
- Personajul Ion: omuleț cu caschetă, mustață, cămașă roșie și o burtă care se clatină (arc amortizat: gravitație, sărituri, mers).
- Fundal care își schimbă nuanța la fiecare nivel.
- Sunete beeper sintetizate: salt, cădere, pași, lovit, nivel terminat, game over.
- Autopilot („simulare”): privește 0,5 secunde în față și alege direcția cea mai sigură. În testele fără fereastră a terminat aproximativ 51 din 72 de niveluri.

## Fișiere
- `main.gd` – tot codul jocului
- `main.tscn` – scena (un singur nod)
- `project.godot` – setările proiectului (fereastră 768×576)

## Rulare
Deschide proiectul în Godot 4.8 (Import → `project.godot`) și apasă F5, sau din terminal:

```powershell
& "C:\Users\BRene\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe" --path "C:\Users\BRene\Documents\JumpingJack"
```

## Neverificat
Aspectul și senzația jocului nu au fost verificate pe ecran de către Claude, doar prin simulări fără fereastră.

## Licență și semnare
Proiectul are licență MIT (vezi [LICENSE](LICENSE)). Politica de semnare a executabilului: [CODE_SIGNING_POLICY.md](CODE_SIGNING_POLICY.md).
