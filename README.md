# Magic Mouse Scroll para Windows 11

Habilite a **rolagem vertical e horizontal** do Apple Magic Mouse em qualquer PC com Windows 11, usando o driver **oficial e assinado da Apple** (do Boot Camp). Sem aplicativo pago e sem programa rodando em segundo plano.

| Modelo | PID Bluetooth | Suporte |
|---|---|---|
| Magic Mouse (1ª geração, pilhas AA) | `030D` | ✅ |
| Magic Mouse 2 (Lightning) | `0269` | ✅ |
| Magic Mouse (USB-C, 2024) | `0323` | ⚠️ experimental |

## Instalação rápida

1. Pareie o Magic Mouse em **Configurações › Bluetooth e dispositivos**.
2. Baixe este repositório (**Code › Download ZIP**) e extraia.
3. Dê dois cliques em **`Instalar.cmd`** e aceite a elevação (UAC).
4. Aguarde. Na primeira vez são baixados cerca de 500 MB de drivers Boot Camp.
5. **Reconecte o mouse (obrigatório).** Desligue o mouse no botão embaixo dele e ligue de novo. Se o cursor não se mexer, vá em **Configurações › Bluetooth e dispositivos**, remova o Magic Mouse e pareie de novo. A configuração continua valendo depois do novo pareamento.
6. Teste a rolagem.

| Arquivo | O que faz |
|---|---|
| `Instalar.cmd` | Instala o driver (se preciso) e ativa a rolagem |
| `Diagnosticar.cmd` | Só lê e mostra o estado: mouse, driver, serviço, filtros |
| `Desinstalar.cmd` | Restaura a configuração original do dispositivo |

## Como funciona

O Windows reconhece o Magic Mouse como um mouse HID genérico (`msmouse.inf` / `mouhid`), que só entende cliques. Os gestos de toque são traduzidos em rolagem pelo driver de filtro da Apple, `applewirelessmouse.sys`. Muitas vezes ele está instalado e rodando (`RUNNING`), mas **não está associado ao dispositivo**. Por isso a rolagem falha, ou só a vertical funciona.

O `Install-MagicMouseScroll.ps1` faz o seguinte:

1. **Detecta** o mouse pelo ID Bluetooth (`BTHENUM\{00001124-…}_VID&0001004C_PID&xxxx`).
2. **Obtém o driver**, se ele não existir. Baixa o [Brigadier](https://github.com/timsutton/brigadier), que baixa o pacote Boot Camp diretamente dos servidores da Apple. Depois instala **somente** o componente `AppleWirelessMouse`, primeiro pelo INF e, como alternativa, pelo `AppleWirelessMouse64.exe`. O `Setup.exe` completo do Boot Camp nunca é executado.
3. **Faz backup** do valor `LowerFilters` atual em `%ProgramData%\MagicMouseScroll\backup-lowerfilters.json`.
4. **Registra** `applewirelessmouse` como `LowerFilters` **apenas no nó do Magic Mouse**, sem mexer na classe de mouses inteira. Se a chave `Enum` negar acesso ao Administrador, a escrita é feita por uma tarefa agendada temporária como SYSTEM.
O script **não** reinicia o dispositivo automaticamente. No Bluetooth, desativar e reativar o mouse por software costuma deixá-lo "conectado" mas sem mover. O Windows só carrega o filtro quando o mouse se reconecta, por isso a reconexão manual é necessária. Se quiser tentar o reinício por software mesmo assim, use `-RestartDevice`.

### Sobre a rolagem horizontal

A rolagem horizontal **não funciona em todos os aplicativos**. O driver envia o evento de rolagem horizontal padrão do Windows, mas cada aplicativo decide se o trata. Funciona em navegadores, no Excel e no Explorador de Arquivos. Em programas mais antigos ou que só leem a roda vertical, não acontece nada. Nesses casos, segurar **Shift** e rolar na vertical costuma rolar na horizontal.

### Opções avançadas

Execute no PowerShell como Administrador:

```powershell
# Usar uma pasta BootCamp que você já baixou
.\scripts\Install-MagicMouseScroll.ps1 -BootCampPath C:\Brigadier\BootCamp-041-89042

# Outro modelo de Mac para o Brigadier (padrão: MacBookPro14,1)
.\scripts\Install-MagicMouseScroll.ps1 -BootCampModel MacBookPro16,1

# Reverter e também remover o serviço e o .sys
.\scripts\Uninstall-MagicMouseScroll.ps1 -RemoveDriver
```

## Solução de problemas

- **Mouse conectado, mas o cursor não se mexe após instalar**: desligue e ligue o mouse. Se não resolver, remova o Magic Mouse em Bluetooth e pareie de novo.
- **"Nenhum Magic Mouse conectado"**: o mouse precisa estar pareado e conectado. Confira no Gerenciador de Dispositivos.
- **Rolagem vertical funciona, horizontal não**: rode `Diagnosticar.cmd`. Se `LowerFilters` não contiver `applewirelessmouse`, rode `Instalar.cmd` de novo.
- **Download do Boot Camp falhou**: baixe manualmente com `brigadier.exe -m MacBookPro14,1` e passe a pasta em `-BootCampPath`.
- **Algo deu errado**: `Desinstalar.cmd` restaura o backup. Antes de instalar, você também pode criar um ponto de restauração (`SystemPropertiesProtection.exe`).

## Avisos

- Os drivers da Apple **não são redistribuídos** neste repositório. Eles são baixados da Apple na sua máquina.
- Esses drivers foram feitos para Macs com Boot Camp. Em PCs comuns funcionam na prática, mas sem garantia oficial.
- Projeto comunitário, sem afiliação com a Apple. Use por sua conta e risco.

## Créditos

- [timsutton/brigadier](https://github.com/timsutton/brigadier): download do Boot Camp
- [sbagirici/apple-magic-mouse-scroll-fix-windows](https://github.com/sbagirici/apple-magic-mouse-scroll-fix-windows): técnica de `LowerFilters`
- [mo94/magic-devices-windows](https://github.com/mo94/magic-devices-windows), [tealtadpole/MagicMouse2DriversWin11x64](https://github.com/tealtadpole/MagicMouse2DriversWin11x64)

## Licença

[MIT](LICENSE)
