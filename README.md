# BeamNG.drive BeamMP Server Autoscript for Proxmox VE

Uno script Bash in stile Community Scripts per creare automaticamente un container LXC Ubuntu su Proxmox VE e installare un server dedicato BeamMP per BeamNG.drive.

Lo script usa il framework `build.func` di Community Scripts per creare il container e poi installa BeamMP Server dentro LXC con un servizio `systemd` dedicato.

## Installazione

Esegui questo comando dalla shell del nodo Proxmox VE quando `beamng.sh` è presente sul branch `main` del repository GitHub:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/VenomDrake/beamng.drive-server-autoscript/main/beamng.sh)"
```

Se il comando restituisce `curl: (22) ... 404`, significa che il file non è ancora stato pubblicato su quel branch GitHub. In quel caso usa il branch in cui hai pubblicato questa modifica, oppure esegui lo script da una copia locale del repository:

```bash
# Esempio: sostituisci <branch> con il nome del branch pubblicato
bash -c "$(curl -fsSL https://raw.githubusercontent.com/VenomDrake/beamng.drive-server-autoscript/<branch>/beamng.sh)"

# In alternativa, da una checkout locale del repository
bash beamng.sh
```

## Requisiti

- Proxmox VE con accesso shell come `root`.
- Connessione Internet dal nodo Proxmox e dal container LXC.
- Architettura `x86_64`/`amd64`.
- Una chiave server BeamMP da inserire in `ServerConfig.toml`: <https://beammp.com/keymaster>.

## Risorse predefinite

| Risorsa | Default |
| --- | ---: |
| CPU | 2 vCPU |
| RAM | 4096 MiB |
| Disco | 20 GB |
| OS | Ubuntu 22.04 |
| Hostname | `beammp` |
| LXC | unprivileged |

Puoi aumentare CPU/RAM/disco dalla modalità Advanced del framework Community Scripts se ospiti molte auto, mod o giocatori.

## Cosa installa

Dentro il container vengono installati:

- Dipendenze di base (`curl`, `wget`, `sudo`, `ca-certificates`, `gnupg`, `jq`, `git`, archivi vari).
- Runtime BeamMP (`liblua5.3-0`, `libssl3`).
- Utente dedicato `beammp`.
- Server in `/opt/beammp`.
- Servizio `systemd` `beammp.service`.
- Script di aggiornamento `/usr/local/bin/beammp-update`.
- Cron per aggiornamento giornaliero alle 04:30 e monitor ogni 5 minuti.

Lo script prova a scaricare la release compatibile dal repository `Hairmivelocity/beammp-server`; se non trova un asset compatibile, usa il repository ufficiale `BeamMP/BeamMP-Server` come fallback.

## Porte da aprire

Apri/inoltra queste porte verso l'IP del container:

| Porta | Protocollo | Uso |
| --- | --- | --- |
| 30814 | UDP | Traffico di gioco BeamMP |
| 30814 | TCP | Connessioni/server list BeamMP |

## Configurazione iniziale

Dopo l'installazione modifica la configurazione:

```bash
pct exec <CTID> -- sudo -u beammp nano /opt/beammp/ServerConfig.toml
```

Imposta almeno:

```toml
AuthKey = "LA_TUA_CHIAVE_BEAMMP"
Name = "Nome del tuo server"
MaxPlayers = 8
Map = "/levels/gridmap_v2/info.json"
```

Poi riavvia il servizio:

```bash
pct exec <CTID> -- systemctl restart beammp.service
```

## Comandi utili

```bash
pct exec <CTID> -- systemctl status beammp.service
pct exec <CTID> -- journalctl -u beammp.service -f
pct exec <CTID> -- sudo -u beammp nano /opt/beammp/ServerConfig.toml
pct exec <CTID> -- systemctl restart beammp.service
pct exec <CTID> -- /usr/local/bin/beammp-update
```

## Aggiornamento server

Lo script configura un aggiornamento automatico giornaliero alle 04:30. Per aggiornare manualmente:

```bash
pct exec <CTID> -- /usr/local/bin/beammp-update
pct exec <CTID> -- systemctl restart beammp.service
```

## Note

- Non usa Docker.
- Non richiede un container privileged.
- BeamMP richiede una `AuthKey` valida per rendere il server utilizzabile/pubblicabile.
- Il file di configurazione principale è `/opt/beammp/ServerConfig.toml`.
