# GRSA dMeal Universal Installer v1.0 — homologação

Instalador Bash do dMeal 0.1.11 para dispositivos Debian/Ubuntu com APT. Seleciona o pacote pela arquitetura, aplica a correção de dependência correspondente ao POP e gera logs. Não armazena credenciais nem o ID remoto.

- amd64: perfil MiniPC; arm64: perfil Raspberry. A arquitetura determina o pacote, não confirma o modelo físico.
- AnyDesk fixado na versão 8.0.4 para os dois perfis, conforme pacotes do fornecedor.
- Raspberry: a dependência minisign é verificada antes da instalação; repositório universe é específico de Ubuntu. Se necessário, utiliza o pacote ARM64, em vez do AMD64 indicado no roteiro anterior.
- MiniPC: em erro de minisign aplica a rotina binário 0.11 + equivs do POP. O pacote equivs registra a dependência, não atualiza o binário; validar e documentar durante homologação.
- DNS: somente com confirmação local, e apenas na conexão Wired connection 1.
- Pacotes dMeal conferidos por SHA-256 e metadados antes da instalação.

## Executar

Após o repositório e os arquivos estarem disponíveis, baixe o script, inspecione seu conteúdo e execute como usuário normal:

```bash
wget https://raw.githubusercontent.com/Caiodalre/projeto-dmeal/main/install.sh -O install.sh
bash install.sh --check
bash install.sh
```

Também é possível clonar o repositório ou extrair o ZIP e executar `bash install.sh`: nesse caso o script utiliza os pacotes locais. É necessário acesso a sudo e internet para os repositórios e o AnyDesk.

Logs: `~/.local/state/grsa-dmeal/`.

### Configurar a conta local suporte

Após a primeira autenticação sudo, o instalador verifica se a conta local `suporte` existe.

- Se não existir, oferece criar uma conta Linux com diretório pessoal e Bash (`sudo useradd -m -s /bin/bash suporte`), definir a senha (`sudo passwd suporte`) e adicionar ao grupo administrativo (`sudo usermod -aG sudo suporte`). A inclusão ocorre somente após a senha ser definida, e o script verifica a associação e consulta a política sudoers.
- Se existir, oferece atualizar a senha. Caso a conta não integre o grupo sudo, oferece conceder privilégios administrativos mediante confirmação separada.
- Se o nome estiver em um serviço de identidades externo (AD/LDAP), não cria conta local conflitante. Sem grupo sudo local, interrompe a concessão de privilégios.

Informe e confirme a nova credencial no terminal; a digitação permanece oculta e fora do log. Não há configuração de sudo sem senha. Para usar novas permissões de grupo, abra uma nova sessão. A senha do AnyDesk deve ser configurada pelo procedimento interno, fora deste repositório.

## Homologação

Executar primeiro em um MiniPC amd64 e um Raspberry arm64 de testes. Validar instalação limpa, minisign ausente, minisign instalado, conexão sem ID, falha de download e reexecução. A versão inicial tem verificação estática e testes de metadados, não testes de instalação física.
