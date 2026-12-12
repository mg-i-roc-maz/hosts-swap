# HostsSwap

App per la barra dei menu di macOS (13+) per gestire `/etc/hosts` con più profili.

## Scarica

Per Mac Apple Silicon (M1 o successivi), macOS 13+:
[**HostsSwap-arm64.zip**](https://github.com/mg-i-roc-maz/hosts-swap/releases/latest/download/HostsSwap-arm64.zip)

1. Apri lo zip e sposta `HostsSwap.app` in Applicazioni.
2. L'app non è notarizzata da Apple, quindi al primo avvio macOS la blocca: vai in
   **Impostazioni di Sistema → Privacy e sicurezza → Apri comunque**.
   In alternativa, dal Terminale: `xattr -dr com.apple.quarantine /Applications/HostsSwap.app`

## Compilare dai sorgenti

    xcode-select --install   # solo se non hai già gli strumenti Apple
    bash build.sh
    mv HostsSwap.app /Applications/
    open /Applications/HostsSwap.app

## Uso

- La password di amministratore viene chiesta una volta, all'avvio.
- Un clic su un profilo lo attiva o disattiva subito.
- **Modifica file hosts…**: modifica le righe di sistema e i profili, importa file, riordina.
- **Aggiungi host…** con l'opzione *Temporaneo*: la riga viene tolta al riavvio successivo.
- Le modifiche al testo nell'editor si scrivono con **Applica**.

## Come scrive il file

HostsSwap gestisce solo il blocco tra `# >>> HostsSwap >>>` e `# <<< HostsSwap <<<`.
Prima di ogni scrittura salva una copia in `/etc/hosts.hostsswap.bak`, poi svuota la cache DNS.

Ripristino: `sudo cp /etc/hosts.hostsswap.bak /etc/hosts`

I profili sono salvati in `~/Library/Application Support/HostsSwap/profiles.json`.
