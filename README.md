# [Dream] 5.4 (build 19)

Sério e mínimo, só sonhos. Tab bar nativa Liquid Glass da Apple intacta
(iOS 26, botão + circular via papel .search); vidro só em controlos
(botões, toast, bolha do tutorial), sem blobs, listas nativas.

5.0 — cofre moeda a moeda:
- Movimentos são a fonte de verdade (event-sourcing-lite): `saved` é
  projeção recalculada; migração 4.x idempotente cria movimento de
  abertura com a diferença e títulos PT viram sentinelas localizadas.
  Editar/apagar movimento (detalhe e Histórico) corrige o total na
  hora; total guardado soma movimentos, nunca um cache.
- Toast com Desfazer (guardar, apagar/editar movimento, apagar/
  arquivar sonho).
- Histórico global (Ritmo → Histórico): extrato por mês, filtro
  Tudo/Marcos/sonho, total do extrato, marcos 25/50/75/100 derivados
  dos movimentos.
- Partilhar sonho/progresso: folha nativa com texto ou cartão imagem
  (preto/branco/azul, marcas do cofre).
- Linguagem simples: sem termos técnicos à vista; chave/cópia/dados
  escondidos em Ajustes → Avançado.
- Localização PT/EN/DE/IT/ES/FR pelo sistema, moeda e datas pelo
  locale; auditoria de strings sem vazamento PT (chave usada ⇒
  tradução nas 5 línguas; categorias/arredondamentos/tutorial via
  variável também traduzidos).
- Precisão: marcas gravadas a cada 10%, marcos com check, dígitos
  tabulares a contar, slider com detents hápticos e marcas, tutorial
  em bolha a apontar elementos reais (âncoras + tab bar).
- Revisão do ritmo (Ritmo → Rever o meu ritmo): só agregados para
  POST /ai/review {locale, aggregates} (+ X-Xkiro-Key se houver),
  cache por hash agregados+locale+dia, texto local se não houver
  resposta. Contrato para o backend integrar.

Preço só com evidência verificada no backend, nunca inventado — mas
isso já não se diz ao utilizador: "Preço da página da loja".











5.1 — vida e cor (uidesign.tips): base com tinta fria (nunca preto
puro), luz ambiente estática do accent para o Liquid Glass refratar,
gradiente accent->violeta no progresso/botão principal/gráfico,
cartões com chip de categoria, total em vidro tingido, e botões de
guardar em grelha 2x2 (o "+€ 20,00" em 4 colunas quebrava).

Site: https://dream.lembre-pan.workers.dev/
Rotina diária: +0.1 por atualização (UI/ícones/temas e correções);
número inteiro novo = função nova. Cada atualização muda este README
e o site do projeto.


5.2 — declutter total (pedido do Pan, hoje): o detalhe do sonho
mostra só o importante — foto funde no fundo na metade de cima,
blur da foto em baixo, janela de vidro na fronteira com
salvo/meta/progresso/%, botão azul largo "Adicionar" que expande
em janela Liquid Glass transparente com valores fixos e slider.
Previsão/ritmo/preço foram para Detalhes e os movimentos para a
sua tela. Ajustes e Ritmo por categorias tipo Ajustes do iPhone:
à vista só as portas (Estilo/Avisos/Arquivados/Avançado/Sobre e
semana/cada sonho/histórico), o resto escondido nas suas telas.

5.2.1 — responsividade (bug do screenshot do Pan): a foto do detalhe
(scaledToFill sem largura contida) ditava uma largura maior que a
tela e empurrava título, valores e botões para fora. Agora a foto
vive num overlay contido (quem dita o tamanho é a moldura), há um
ratio global a partir da largura real (base 390pt, mínimo 0.82) no
detalhe, e auditoria em todas as telas: textos/valores com
fitLine (encolhem em vez de empurrar), grelhas adaptativas para
ícones/cores, campos flexíveis e teto de Dynamic Type xxLarge.

5.3 — cor com identidade (rotina diária +0.1): cada categoria ganha
cor própria (chip na lista e foto-placeholder), o gradiente passa a
acompanhar a cor de destaque escolhida (companheira por rotação de
matiz, sem violeta fixo), +4 cores de destaque (índigo, rosa forte,
céu, menta — 10 no total), +4 ícones alternativos do app (Violet,
Sunset, Mint, Sky) e portas dos Ajustes com ícone branco em quadrado
colorido, como nos Ajustes do iPhone. Sem função nova, sem textos
novos: só UI/ícones/temas, declutter da 5.2 intacto.

5.3.1 — correções do Pan: barras de progresso limpas (sem linhas/
marcas dentro da barra e sem percentagens 25/50/75/100 por baixo,
em todas as telas e no cartão de partilha); no detalhe a foto já
não é fundo nem fica fixa a seguir o scroll — é só o cabeçalho no
topo, dentro do scroll, sem blur dela em baixo; e a zona atrás da
tab bar fica exatamente da cor do fundo (sem faixa branca/clara:
luz ambiente de baixo removida e fundo até às bordas no detalhe).
Inconsistências corrigidas na mesma 5.3.1: fundo padronizado em
todas as telas (Histórico/Revisão/Editar já não têm fundo próprio),
header sempre da cor do fundo (contraste do título/voltar não
depende da foto), um único botão voltar (o nativo), clipping do
badge de categoria e da % na lista, chips do Histórico e grelhas
do Estilo (cores/ícones) com folga, e termos unificados:
Guardado (Saved) e Histórico (History) em todo o lado.

5.4 — brilho discreto (rotina diária +0.1, 2027-01-01): barra de
progresso continua limpa (sem marcas/%) mas ganha brilho de vidro
no topo do preenchimento; foto-placeholder com disco de vidro atrás
do símbolo da categoria; +2 cores de destaque (coral e ouro — 12 no
total) com anel de seleção legível também em cor clara; +2 ícones
alternativos (Gold e Midnight — 11 no total); e o Sobre já não fica
preso numa versão escrita à mão (estava em 5.3): lê a versão real
do app. Sem função nova, sem textos novos.
