# Manga3

**English:** [README.md](README.md)

**Código:** [github.com/yangrandeza/Manga3](https://github.com/yangrandeza/Manga3) · **Releases:** [github.com/yangrandeza/Manga3/releases](https://github.com/yangrandeza/Manga3/releases)

Leitor de mangá não oficial para um **iPad 3** com jailbreak (iOS 9.3.5, 32 bits) e o servidor pequeno que o torna possível. O Manga3 se chamava MangaDex3. A versão 2.3.0 em diante substitui esse pacote antigo e, na primeira abertura, move a biblioteca, o progresso e os downloads para este app.

O iPad 3 não ganhou uma vida nova da Apple. Este projeto tenta dar uma. yangrandeza escreveu o app e o servidor do zero, para o próprio iPad, e publicou os dois sob a licença MIT.

O iOS 9 não completa o TLS moderno que o MangaDex exige. O iPad fala HTTP simples com um servidor seu. Esse servidor fala HTTPS com o MangaDex e devolve JSON pequeno e JPEG.

```mermaid
flowchart LR
  iPad["App do iPad 3\niOS 9, HTTP"] --> Server["Seu servidor Manga3\nporta 8095"]
  Server --> MD["API do MangaDex\nHTTPS"]
```

## Capturas

As capturas do app no iPad entram aqui. As mesmas telas existem em português do Brasil e em inglês. Mais → Idioma do app escolhe Automático (o idioma do iPad), Português (Brasil) ou English.

## O que tem

Versão 2.5.0. A interface do app está em português do Brasil e em inglês. Os créditos completos estão em [README.md](README.md) e em [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

- Perfis, no estilo de quem está lendo. O primeiro se chama Perfil 1. A criação passa por nome, cor, idiomas, filtro de conteúdo, direção de leitura, PIN opcional de 4 números e "somente neste iPad". Dá para pular.
- Idiomas dos capítulos por perfil, com português do Brasil no topo e uma ordem que você muda. O servidor usa essa lista.
- Filtro de conteúdo com as quatro classificações do MangaDex: livre, sugestivo, erótico e pornográfico, mais tags excluídas. O servidor aplica a lista salva. A busca só pode apertar, não alargar.
- Biblioteca em grade de capas, estantes (Lendo, Quero ler, Concluído, Pausado), selo de não lidos e uma faixa Continuar.
- Histórico agrupado por mangá. A linha abre a ficha. Continuar retoma o capítulo e a página.
- Aba Novos, com capítulos novos dos mangás guardados.
- Descobrir quando a busca está vazia: Popular e Atualizados. A busca manda o título digitado. A folha Filtros tem ordem, status, demografia, tags e as classificações que esta busca pode usar.
- Leitor da direita para a esquerda, da esquerda para a direita ou vertical. Zoom de 1× a 3×, inclusive nas duas páginas de uma página dupla. Controle de página, brilho, noite, barras que somem depois de uns segundos, e a lista de capítulos aberta pelo título.
- Downloads offline. No Wi-Fi o app pode baixar os próximos não lidos do que você está lendo. O arquivo só sai do disco quando nenhum perfil ainda precisa dele. O progresso fica no iPad e pode sincronizar depois.
- Sincronização opcional de um perfil que não é "somente neste iPad": biblioteca, progresso, ajustes e filtro de conteúdo.
- Idioma do app em Mais: Automático (segue o iPad), Português (Brasil) ou English. Isso é separado dos idiomas dos capítulos do perfil.
- Busca, Descobrir (Popular) e Atualizados usam paginação explícita: Anterior, Página X de Y e Próxima, com cerca de 24 mangás por página. Trocar de página substitui a lista, volta ao topo e solta as capas da página anterior. A cache de capas fica limitada para o iPad 3 de 1 GB.
- Qualidade das páginas, em Mais e no leitor: Econômica ou Alta. Alta usa as páginas originais.

## Requisitos

- Um iPad 3 com jailbreak no iOS 9, ou outro aparelho armv7 com iOS 9 ou mais novo. O pacote é rootful (`iphoneos-arm`) e instala em `/Applications`.
- Uma máquina com Docker para o servidor. Um núcleo e algumas centenas de megabytes bastam para uso pessoal.
- Um caminho de rede do iPad até essa máquina. O app usa HTTP, não HTTPS.

## Começar

O servidor é a imagem Docker publicada [`ghcr.io/yangrandeza/manga3-server`](https://github.com/yangrandeza/Manga3/pkgs/container/manga3-server), nas tags `2.5.0` e `latest`. O começo rápido só baixa essa imagem.

1. Copie o exemplo e defina uma senha de pelo menos 8 caracteres.

   ```bash
   cp .env.example .env
   ```

2. Suba o servidor.

   ```bash
   docker compose up -d
   ```

   O Compose baixa `ghcr.io/yangrandeza/manga3-server` e escuta na porta 8095. O serviço se chama `manga3`.

3. Abra `http://SEU-SERVIDOR:8095/health`. A resposta traz `"ok": true`. No iPad, o endereço é `http://SEU-SERVIDOR:8095` e a senha é a mesma.

O servidor encerra na hora se `APP_PASSWORD` estiver vazio ou tiver menos de 8 caracteres. Compilar este repositório está em [Compilar](#compilar).

## Instalar o app

Baixe [`com.yangrandeza.manga3_2.5.0_iphoneos-arm.deb`](https://github.com/yangrandeza/Manga3/releases/download/v2.5.0/com.yangrandeza.manga3_2.5.0_iphoneos-arm.deb) na [release v2.5.0](https://github.com/yangrandeza/Manga3/releases/tag/v2.5.0). A instalação substitui o pacote antigo do MangaDex3. A primeira abertura move a biblioteca, o progresso e os downloads para o Manga3.

1. Copie o `.deb` para o iPad.
2. Abra no Filza ou no iFile e instale.
3. Instalar um pacote que não vem de um repositório Cydia assinado pede o AppSync Unified, ou um equivalente que aceite pacote sem assinatura. Se o ícone não aparecer, faça um respring.

Um repositório Cydia é uma pasta de `.deb` mais um índice `Packages`, servida por HTTP. Aponte o Cydia para esse endereço. O identificador do pacote é `com.yangrandeza.manga3`. O app fica em `/Applications/Manga3.app`.

## Primeira abertura

1. O app abre em **Quem está lendo?**. O Perfil 1 já existe. Dá para criar outro. São quatro telas curtas, e dá para pular.
2. Sem senha, abre a tela do servidor. Coloque `http://SEU-SERVIDOR:8095` e a senha, e teste a conexão.
3. A busca começa no Descobrir. **Favoritar** guarda o mangá. **Continuar** na biblioteca abre a última página.

O app fala português do Brasil e inglês. Mais → Idioma do app fica em Automático, Português (Brasil) ou English. Os idiomas dos capítulos continuam no perfil, em Editar perfil → Idiomas dos capítulos.

## Configuração

| Variável | Padrão | Para que serve |
| --- | --- | --- |
| `APP_PASSWORD` | nenhum | Obrigatória. No mínimo 8 caracteres. O iPad manda em `X-App-Password` e em Basic, com usuário `leitor`. |
| `PROXY_TOKEN` | nenhum | Nome antigo do mesmo segredo, só se `APP_PASSWORD` estiver vazio. |
| `PORT` | `8095` | Porta na sua máquina. Dentro do contêiner o servidor escuta na 8095. |
| `DATA_DIR` | `/data` | Banco dos perfis e cache. No Docker isto fica no volume `manga3-data`. |
| `MANGADEX_USER_AGENT` | um texto do Manga3 | User-Agent que o servidor manda ao MangaDex. O MangaDex pede que o cliente se identifique. |
| `IMAGE_CACHE_MAX_MB` | `150` | Cache em disco das imagens. |
| `IMAGE_MAX_SIDE` | `1536` | Maior lado de uma página recomprimida, em pixels. |
| `JPEG_QUALITY` | `72` | Qualidade do JPEG depois de recomprimir. |
| `ATHOME_FORCE_443` | `1` | Pedir ao MangaDex@Home a porta 443. |
| `CONTENT_RATINGS` | `safe,suggestive,erotica` | Teto usado só enquanto o perfil ainda não tem filtro salvo. O filtro do perfil ganha depois que sincroniza. |

## Compilar

### Servidor

O começo rápido baixa a imagem publicada. Para construir este repositório:

```bash
docker build -t ghcr.io/yangrandeza/manga3-server:latest ./backend
docker compose up -d
```

Na pasta `backend/`, `docker compose up -d --build` faz o mesmo. Sem Docker:

```bash
python3 -m venv .venv
.venv/bin/pip install -r backend/requirements.txt
cd backend
APP_PASSWORD='escolha-uma-senha-longa' DATA_DIR=/tmp/mangadex3-data \
  ../.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8095
```

Testes:

```bash
cd backend && PYTHONPATH=. ../.venv/bin/pytest tests -q
```

### App do iPad

O app é Objective-C, Theos, `ARCHS=armv7`, alvo iOS 9.0, SDK iOS 9.3. O GitHub Actions não compila: o SDK 9.3 não é redistribuído. Compile numa máquina que já tenha o Theos e esse SDK.

```bash
export THEOS=$HOME/theos
cd ios
make package FINALPACKAGE=1
```

O pacote sai em `ios/packages/`. Numa tag `v*`, o workflow de release anexa o `.deb` que já está no repositório. Ele não compila outro.

## Segurança

O app fala HTTP. Quem estiver no caminho entre o iPad e o servidor lê a senha e as páginas.

- Defina `APP_PASSWORD`. Sem senha o servidor não sobe.
- Não publique a porta 8095 na internet aberta.
- Use numa rede em que você confia, ou chegue ao servidor por uma VPN.
- A senha é um segredo do servidor, não uma conta do MangaDex, e não é uma senha por perfil. O PIN só tranca o perfil no iPad.

## Perguntas

**O iPad não conecta.** A URL começa com `http://`, inclui a porta, e o iPad alcança essa máquina. `https://` neste servidor não é o que o app faz.

**A busca não acha.** Valem os idiomas e o filtro de conteúdo do perfil. Um título que só existe numa língua que você não marcou não aparece. Alargue em Mais, Perfil, Filtro de conteúdo.

**A capa fica em branco sem rede.** A capa fica guardada depois da primeira abertura. Um mangá que você nunca abriu online ainda não tem arquivo de capa. Capítulo baixado abre mesmo assim.

**O perfil voltou depois de eu excluir.** Excluir um perfil sincronizado manda um túmulo ao servidor. O iPad precisa alcançar o servidor uma vez. Perfil "somente neste iPad" sai só do aparelho e não está no servidor.

**Dá para ler meu CBZ ou PDF?** Não nesta versão.

## Adiante

Nada disto está prometido. Um painel web e a leitura de PDF, EPUB e CBZ próprios foram conversados e ficaram de fora de propósito. Seriam outro trabalho.

## Contribuir

Veja [CONTRIBUTING.md](CONTRIBUTING.md). Bug e ideia: use os modelos de issue. Não inclua senha nem endereço do servidor.

## Aviso

O Manga3 é não oficial. Não é afiliado, endossado nem apoiado pelo MangaDex. Usa a API pública do MangaDex e deve seguir as regras dessa API. Não tem anúncio e não é um meio de ganhar dinheiro com o trabalho de scanlation. As páginas creditam os grupos que o MangaDex devolve.

O app e o servidor são entregues como estão, sob a licença MIT.

## Licença

MIT. Copyright (c) 2026 yangrandeza. Veja [LICENSE](LICENSE).
