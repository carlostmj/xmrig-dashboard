# XMRig Dashboard — Real-Time Telemetry & Control Panel

![XMRig Dashboard Banner](assets/banner.png)

Painel web leve e responsivo para monitorar e controlar o minerador **XMRig** em tempo real no Windows, sem depender de Node.js ou Python.

## Recursos

- **Interface Moderna & Responsiva (Dark Mode):** Construída com **Tailwind CSS**, **Font Awesome**, **jQuery**, **Axios** e **Chart.js**, com *drawer* lateral no mobile.
- **Navegação por Áreas (SPA) na Sidebar:**
  - **Visão Geral:** KPIs principais, gráfico Chart.js e logs compactos em layout `9 + 3` colunas.
  - **Núcleos CPU:** Grade dedicada com desempenho individual por núcleo físico e atualização DOM otimizada (sem recriar nós a cada ciclo).
  - **Logs ao Vivo:** Terminal em tela cheia com filtro/busca em tempo real e botão de cópia.
  - **Configurações:** Informações da instância, alternância de idioma, Modo Demo e limpeza de histórico.
- **Internacionalização (i18n):** Troca instantânea entre **Português (PT-BR)** e **Inglês (EN)** pela navbar.
- **Navbar com Dropdowns Funcionais:**
  - Seleção de intervalo de *polling* (`1s`, `2s`, `5s`, `10s`, `Pausado`).
  - Controle remoto do XMRig (**Pausar** / **Retomar** via JSON-RPC).
  - Alternância de moeda (**BRL / USD**) e exportação de snapshot em **JSON**.
- **Histórico Persistente:** O gráfico salva até 120 pontos no `localStorage` do navegador (não zera ao recarregar a página).
- **Servidor Nativo Windows:** `server.ps1` usa `System.Net.HttpListener` nativo do PowerShell e lê automaticamente a carteira e o `access-token` de `..\config.json`.

## Estrutura do Projeto

```text
dashboard/
├── assets/
│   └── banner.png          # Banner do repositório
├── index.html              # Interface web (Tailwind + jQuery + Axios + Chart.js)
├── server.ps1              # Servidor HTTP local + proxy da API do XMRig / Pool / CoinGecko
├── iniciar_painel.cmd      # Atalho para subir o servidor e abrir o navegador
├── .gitignore
└── README.md
```

## Como Usar

1. No `config.json` do seu XMRig (pasta pai), habilite a API HTTP local:
   ```json
   "http": {
       "enabled": true,
       "host": "127.0.0.1",
       "port": 18088,
       "access-token": "xmrig_local_2026",
       "restricted": false
   }
   ```
2. Inicie o `xmrig.exe`.
3. Execute `iniciar_painel.cmd` (ou `powershell -ExecutionPolicy Bypass -File server.ps1`) e acesse:
   ```text
   http://127.0.0.1:8080
   ```

## Endpoints Locais (`server.ps1`)

| Rota | Método | Descrição |
| :--- | :--- | :--- |
| `/` | `GET` | Serve o painel `index.html` |
| `/api/summary` | `GET` | Proxy de `/2/summary` + uso de CPU e RAM do Windows |
| `/api/backends` | `GET` | Proxy de `/2/backends` (hashrate individual por thread) |
| `/api/pool` | `GET` | Estatísticas da carteira na pool SupportXMR (cache 30s) |
| `/api/market` | `GET` | Dificuldade da rede e cotação XMR em BRL/USD (cache 60s) |
| `/api/logs` | `GET` | Últimas 50 linhas do `xmrig.log` |
| `/api/control` | `POST` | Envia `pause` ou `resume` para o XMRig via `/json_rpc` |

## Licença

MIT
