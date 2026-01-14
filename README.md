# fix_network.sh

Script interactif de récupération réseau pour Ubuntu/Debian.

## Installation

```bash
chmod +x fix_network.sh
sudo ./fix_network.sh
```

## Fonctionnalités

- Détection auto des interfaces Ethernet
- Configuration IP statique ou DHCP
- Tests de connectivité intégrés (passerelle, internet, DNS)
- Validation des entrées utilisateur

## Paramètres par défaut

| Paramètre | Valeur |
|-----------|--------|
| IP | 192.168.1.50/24 |
| Passerelle | 192.168.1.1 |
| DNS | 8.8.8.8, 1.1.1.1 |

## Licence

MIT
