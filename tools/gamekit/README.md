# Gamekit

CLI e TUI em Go para preparar Linux para jogos. Primeira versão funcional: diagnóstico, plano de instalação e perfis de execução. Usa Bubble Tea e Lip Gloss.

```sh
go build -o gamekit ./cmd/gamekit
./gamekit
./gamekit doctor --json
./gamekit setup
./gamekit setup --apply
./gamekit add --hud jogo -- /caminho/do/jogo --argumento
./gamekit play --dry-run jogo
./gamekit play jogo
./gamekit add --gamescope --fps 120 steam -- steam -bigpicture
./gamekit boost --dry-run -- /caminho/do/jogo
./gamekit boost -- /caminho/do/jogo
./gamekit metrics
./gamekit metrics list
```

A instalação usa os repositórios já habilitados de Arch, Debian/Ubuntu, Fedora e openSUSE. Pacotes podem não existir em determinadas versões/repositórios. Não habilita repositórios, não troca drivers e não executa atualização geral. `setup` apenas mostra o comando; `--apply` executa via sudo com prompts do gerenciador.

Perfis ficam em `$XDG_CONFIG_HOME/gamekit/profiles.json` (padrão `~/.config/gamekit/profiles.json`). `profiles` lista; `remove NOME` exclui. Argumentos são passados diretamente ao processo, sem interpretação pelo shell. Para comandos que já usam `--`, o primeiro separador após o nome delimita o executável. Flags devem preceder o nome do perfil.

A TUI é um cliente da própria CLI: consultas usam JSON e alterações/execução passam pelos comandos do mesmo binário. Tab/←→ troca página, ↑↓ escolhe item e PgUp/PgDn rola o conteúdo. `n` abre o editor de perfil, `e` edita, `d` remove com confirmação, `v` mostra prévia e Enter executa o perfil. No editor, Tab muda campo, Ctrl+U limpa, Ctrl+S salva e Esc cancela. Executável e argumentos são campos separados; cada argumento ocupa uma linha (Enter adiciona linha). `a` abre análise de executável local. Setup mostra o plano e exige confirmação antes de chamar `setup --apply`.

GameMode solicita otimizações temporárias ao daemon conforme configuração, hardware e permissões. Gamescope é opt-in e pode reduzir desempenho em alguns ambientes. HUD permite observar desempenho; não é um boost. Gamescope com HUD exige `mangoapp`, cuja instalação varia por distro e não faz parte do plano base. Um limite de FPS só é usado com Gamescope.

Para Steam, use `gamemoderun %command%` nas opções de inicialização do jogo para envolver o processo correto. Envolver apenas Steam, sobretudo se já estiver aberto, não garante otimização do jogo. Apps Flatpak precisam das ferramentas/extensões apropriadas dentro do sandbox; o setup atual trata ferramentas do host.

`proton` encontra versões em caminhos padrão do Steam nativo e Flatpak e explica a seleção por jogo. Ainda não baixa GE, altera a versão escolhida pelo Steam ou varre bibliotecas Steam em outros discos. Nenhuma versão é universalmente melhor. Comece pelo estável e compare Experimental/GE quando houver uma necessidade específica.

## Escopo futuro

Instalação verificada de Proton GE; benchmark reproduzível de FPS/frametime; adaptadores GPU/Vulkan e 32-bit; perfis de energia com restauração e recuperação após falha; integrações de compositor por ambiente. Não há overclock, mudanças de kernel/sysctl, desligamento de mitigations ou encerramento de apps nesta versão.

## Validação

```sh
go test ./...
go vet ./...
```

Fontes: [Bubble Tea](https://pkg.go.dev/github.com/charmbracelet/bubbletea), [GameMode](https://github.com/FeralInteractive/gamemode), [Gamescope](https://github.com/ValveSoftware/gamescope), [MangoHud](https://github.com/flightlessmango/MangoHud), [Proton](https://github.com/ValveSoftware/Proton).

## Steam Hub por jogo

```sh
./gamekit games
./gamekit games --json --root /mnt/disco/SteamLibrary
./gamekit launch 287700
./gamekit launch --json --binary /caminho/mgsvtpp.exe 287700
```

A aba **Steam** descobre manifests do Steam nativo/Flatpak e lê `libraryfolders.vdf` para bibliotecas externas. ↑↓ escolhe o jogo e Enter consulta a CLI para gerar opções de inicialização e a alternativa de medição com MangoHud. `i` abre um perfil para iniciar o jogo pelo Steam; revise e salve. As opções do processo do jogo continuam sendo configuradas no Steam. `b` permite informar uma biblioteca extra na interface. `--root` adiciona um diretório Steam/SteamLibrary na CLI. Erros de manifests são exibidos como avisos. A TUI mostra até sete itens ao redor da seleção. Bibliotecas adicionais ficam ativas durante a sessão.

As recomendações usam AppID e ferramentas detectadas. MGSV (287700) tem uma entrada identificada no catálogo, ainda sem tweaks exclusivos validados: a recomendação é a baseline disponível. Jogos desconhecidos também recebem baseline, nunca flags inventadas. Quando o jogo não é encontrado localmente, a CLI retorna apenas `%command%`, pois não conhece seu cliente/sandbox. Steam Flatpak também recebe baseline sem wrappers do host.

`--binary` lê cabeçalhos ELF/PE e informa formato/arquitetura, sem executar o arquivo. Isso não identifica automaticamente engine/API gráfica, gargalos ou o melhor Proton. Não modifica arquivos de configuração Steam; copie a string para Propriedades > Geral > Opções de inicialização. O hub não importa opções existentes: preserve seus argumentos atuais ao editar no Steam.

Máxima performance por jogo ainda exige benchmark comparável na máquina. O hub fornece o ponto de partida e explicita a ausência de validação; não promete ganho de FPS. Próxima etapa: catálogo versionado de regras por AppID + GPU/driver/Proton, com fonte, condições e medições A/B persistidas.

## Hydra e jogos por caminho

```sh
./gamekit hydra
./gamekit hydra --db /caminho/hydralauncher/hydra-db --json
./gamekit local --path '/jogos/MGSV/mgsvtpp.exe' --name 'Metal Gear Solid V' --appid 287700
```

A CLI `hydra` mostra opções atuais, Proton/prefixo e toggles. Na aba **Hydra**, escolha o jogo e Enter analisa o executável via CLI; `i` abre um perfil de lançamento pelo deep link do Hydra, preservando a configuração do launcher. `b` permite escolher o banco personalizado na interface. A descoberta lê somente o sublevel `games` do LevelDB atual do Hydra (`!games!`), sem alterar registros. Procura `hydra-db` nos diretórios `hydralauncher`, `Hydra` e `hydra` dentro de XDG_CONFIG_HOME. Para instalação portátil, staging, Flatpak ou caminho personalizado, informe `--db` com o diretório exato do banco. Feche o Hydra se o banco estiver bloqueado. Versões antigas com outro formato de banco ainda não têm adaptador; avisos são apresentados pela CLI.

`local --path` aceita o arquivo executável ELF/PE, não uma pasta, e analisa o cabeçalho. O nome é opcional; AppID só deve ser informado quando conhecido. Não há identificação segura do título apenas pelo nome do arquivo. O template `%command%` descreve a cadeia de execução; fora do Steam ele não deve ser colado como argumento literal. No Hydra, prefira os toggles nativos GameMode/MangoHud e preserve o Proton/prefixo e opções existentes. A análise não inicia jogos nem executa `.exe` diretamente. Perfis de lançamento são criados e revisados na TUI; o usuário pode iniciar depois pela aba Perfis. Para execução direta com Wine, use `wine` no campo Executável e o caminho do `.exe` como argumento, preservando o prefixo necessário.

Adaptador baseado no [banco do Hydra](https://github.com/hydralauncher/hydra/blob/main/src/main/level/level.ts), [sublevel games](https://github.com/hydralauncher/hydra/blob/main/src/main/level/sublevels/games.ts) e [campos de Game](https://github.com/hydralauncher/hydra/blob/main/src/types/level.types.ts).

### Resolução adaptativa experimental

Em Hyprland/Wayland, com `gamescope`, `hyprctl` e `xprop` disponíveis,
use um perfil com Gamescope e passe a meta ao iniciar o jogo:

```sh
./gamekit play --target-fps 30 --dry-run pes2019
./gamekit play --target-fps 30 pes2019
```

A CLI identifica o monitor da janela do Gamescope e usa o modo ativo,
incluindo a rotação. A largura e a altura da tela virtual são ajustadas
juntas, entre 60% e 100% do modo virtual de referência, limitado a
1280×720 e calculado na proporção do monitor, com arredondamento ao
pixel. O Gamescope continua em tela cheia. A detecção é
repetida durante a sessão e os ajustes ficam suspensos enquanto o
monitor estiver indisponível. Entre ajustes motivados por FPS há pelo
menos 30 segundos. A CLI exige duas medições consecutivas para baixar
a resolução e três para subir. Uma mudança de monitor ou modo pode
exigir um ajuste imediato para manter a proporção.

A meta usa o FPS médio reportado pelo compositor. O jogo precisa
responder à troca de modo da tela virtual durante a execução para
reduzir o custo de renderização. No PES 2019, a estabilidade dos
30 FPS em partida ainda precisa ser medida. Para permitir que o
controlador detecte folga para aumentar a resolução, use o perfil
com `--fps=0`.

Na Steam, use o caminho absoluto do binário compilado nas opções de
inicialização. O boost roda dentro do Gamescope e recebe o comando
original do Proton:

```sh
PROTON_DISABLE_LSTEAMCLIENT=1 /caminho/para/gamekit run --target-fps 30 -- /caminho/para/gamekit boost %command%
```

## Boost e métricas

O antigo wrapper `game-boost` e os binários `gbm-agent`/`gbm-view` foram
incorporados ao `gamekit`. `boost` ativa o perfil de energia `performance`,
GameMode e MangoHud, grava métricas em segundo plano e restaura o perfil ao
encerrar — inclusive em Ctrl+C ou falha do jogo:

```sh
gamekit boost --dry-run -- /caminho/jogo      # mostra o plano
gamekit boost --no-metrics -- /caminho/jogo   # sem coleta
gamekit boost --name "PES 2019" -- %command%  # nome da sessão
```

No Steam e no Hydra, use o caminho absoluto do binário nas opções de
inicialização: `/caminho/para/gamekit boost %command%`. O boost detecta o
AppID (`SteamAppId`/`GAMEID`), resolve o nome pelo manifest do Steam quando
possível e cria a sessão em `~/.local/share/gamekit/sessions/`. As sessões
antigas de `~/.local/share/game-boost/sessions/` continuam legíveis.

As métricas são lidas de sysfs/procfs (GPU AMD, `k10temp`/`coretemp`,
memória) e do CSV do MangoHud gravado na própria sessão; sensores ausentes
aparecem como `—`. Para consultar:

```sh
gamekit metrics              # TUI
gamekit metrics list         # tabela
gamekit metrics --json       # resumo em JSON
gamekit metrics --last       # última sessão
gamekit metrics SESSÃO       # resumo textual
```

A aba **Métricas** da TUI lista as sessões; Enter abre o resumo. Não há
overclock, troca de driver nem desligamento de mitigations.

