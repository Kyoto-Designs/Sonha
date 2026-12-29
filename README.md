# [ Sonha ] 2.0 — atlas editorial de desejos
Redesign radical: papel quente/tinta/verde-garrafa/latão, serif editorial, índice numerado, progresso-régua. Sem cards gigantes, sem rosa/navy, Liquid Glass só na barra flutuante.
Funcional: sonhos c/ imagem (link/foto/monograma), preço real por link (backend Cloudflare /price + fallback direto og/JSON-LD/€), histórico+alerta queda, arredondamento, entrada mágica on-device PT/EN/DE c/ confirmação, cofrinhos, recorrentes semanais, previsão por ritmo real 28d, metas semanais/mensais+orçamento, categorias/prioridade/arquivar, estatísticas Charts, round-up troco, notificações progresso, backup JSON/CSV + sync Cloudflare (chave do utilizador), widget WidgetKit (app group group.com.kyoto.sonha — requer entitlement na assinatura; sem ele mostra placeholder).
Backend: https://sonha-api.lembre-pan.workers.dev (/health /price /sync/:id)
Build: XcodeGen project.yml -> IPA unsigned via GitHub Actions (workflow sonha.yml).
Build run 2 cancelado na fila do runner macOS; retrigger.
Run 4 tambem cancelado na fila (15 min); retrigger 2.
Run 5 tambem cancelado na fila; retrigger 3.
Run 6 tambem cancelado na fila; retrigger 4.
Run 7 pegou runner; build falhou, diagnostico annotations.
Run 8 cancelado na fila; retrigger 5.
Run 9 erro forecast main-actor corrigido.
