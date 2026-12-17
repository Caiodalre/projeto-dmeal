# GRSA dMeal Universal Installer v1.1 — homologação

Instalação padronizada em Debian/Ubuntu/Raspberry Pi OS de 64 bits. O instalador identifica a arquitetura do **sistema operacional** com `dpkg --print-architecture` (não identifica o modelo físico).

## Pacotes

| Etapa | MiniPC (`amd64`) | Raspberry (`arm64`) |
|---|---|---|
| AnyDesk 8.1.1 | anydesk_8.1.1-1_amd64.deb | anydesk_8.1.1-1_arm64.deb |
| RustDesk 1.5.5 | rustdesk-1.5.5-x86_64.deb | rustdesk-1.5.5-aarch64.deb |
| dMeal 0.1.11 | dmeal-app-0.1.11-amd64.deb | dmeal-app-0.1.11-arm64.deb |

AnyDesk e RustDesk são obtidos diretamente dos fornecedores, e dMeal deste repositório. Todos os pacotes são verificados por SHA-256, nome, versão e arquitetura antes de instalar. Os hashes correspondem aos arquivos fornecidos para homologação; AnyDesk usa o nome oficial de download sem o sufixo `-1`. Os quatro binários de terceiros não são duplicados neste repositório. Se o download divergir do hash ou não estiver disponível, use o pacote local previamente validado: não desative a verificação.

## Executar

Em um terminal local interativo, como usuário normal com sudo, internet e wget:

```bash
wget https://raw.githubusercontent.com/Caiodalre/projeto-dmeal/main/install.sh -O install.sh
bash install.sh --check
bash install.sh
```

Opcional: coloque os arquivos da tabela na mesma pasta do script ou em uma pasta separada. O instalador prioriza cópias locais, verifica-as antes de usar e baixa o que faltar.

```bash
DMEAL_PACKAGE_DIR=/caminho/pacotes bash install.sh --check
DMEAL_PACKAGE_DIR=/caminho/pacotes bash install.sh
```

O modo `--check` não instala, não atualiza e não cria conta. Valida os pacotes locais disponíveis e lista os que serão baixados. Não use sudo para chamar o script inteiro.

## Sequência

1. **01_CONTA_SUPORTE** — criará a conta local `suporte` com diretório pessoal, senha digitada no terminal e grupo sudo. Se já existir, poderá atualizar a senha. Exige conta ativa e grupo sudo; evita conflito AD/LDAP. Não configura sudo sem senha. A senha master aprovada internamente é informada e confirmada via `passwd`, nunca incorporada ao script ou log. Abra nova sessão para usar novos grupos.
2. **02_DEPENDENCIAS_RASPBERRY** — em todo ARM64, executa atualização dos índices APT e instalação/atualização de minisign antes dos aplicativos, conforme POP. No Ubuntu, habilita universe se necessário; não mistura repositórios Ubuntu em Debian/Raspberry Pi OS. Não executa upgrade integral do SO.
   **02_DEPENDENCIAS_MINIPC** — não executa atualização preventiva. Em erro de instalação, atualiza os índices e tenta corrigir a dependência (APT fix-broken ou minisign nativo), com nova tentativa. O fallback legado de minisign/equivs do POP exige confirmação local; esse recurso não equivale a um pacote nativo e precisa de homologação.
3. **03_ANYDESK** — instala AnyDesk, verifica serviço e presença do ID (não registra o ID). Correção opcional de DNS do POP apenas com confirmação, pois pode interromper rede remota.
4. **04_RUSTDESK** — instala RustDesk e verifica o serviço.
5. **05_DMEAL** — instala dMeal e verifica a unidade dmeal-updater.path. Valide visualmente o cardápio.

APT resolve as dependências declaradas pelos três pacotes normalmente. Versões iguais ou superiores já instaladas serão preservadas. Falha de conta ou atualização preventiva no Raspberry interrompe a instalação; falha de um aplicativo é registrada e não impede a tentativa dos demais. Avisos de serviço/ID não equivalem a falha de instalação. Senhas remotas e conexão efetiva devem ser configuradas/validadas pelo procedimento interno.

## Identificar e documentar erros

Logs privados por execução em `~/.local/state/grsa-dmeal/install-AAAAmmdd-HHMMSS-PID.log`. Contêm hostname, sistema, arquitetura, etapa, comando, saída do APT, código de retorno e resumo final. Não registrar nem compartilhar credenciais ou IDs remotos.

```bash
ls -lt ~/.local/state/grsa-dmeal/
grep -E '\[ERRO\]|\[AVISO\]|ERRO \(|Falhas:' ~/.local/state/grsa-dmeal/install-*.log
```

| Código da etapa | Problema |
|---|---|
| 21–23 | Raspberry: índices APT, minisign ou verificação do binário |
| 31–33 | Cópia, download ou integridade/metadados do pacote |
| 41–45 | Atualização dos índices, minisign, reparação APT, nova tentativa ou verificação de instalação |

O resumo indica OK, OK COM AVISO, ERRO ou NÃO EXECUTADO. O script retorna 1 quando há falhas definitivas, 2 para arquitetura/argumento inválido e 130 para interrupção. Uma recusa inicial não instala nada.

## Homologação

```bash
bash check-packages.sh
DMEAL_PACKAGE_DIR=/caminho/pacotes bash check-packages.sh
```

O teste estático verifica os dois perfis e os metadados dos pacotes locais; não executa instalação real. Antes de liberar em escala, validar um MiniPC e um Raspberry: instalação limpa, reexecução, senha, atualização preventiva, falha APT, ausência de rede, pacote incorreto, acesso remoto e exibição do cardápio. Não configure senha master compartilhada no repositório público.
