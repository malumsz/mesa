# Capas com IA

No editor de receitas, adicione título e ingredientes e toque em “Gerar capa com IA”.
A prévia permite usar ou descartar a imagem. A capa só é gravada ao salvar a receita.
O estilo fixo usa vista de cima, fundo branco e prato redondo branco; sopas e bebidas
usam tigela ou xícara branca. O modelo pode variar a composição.

## Ativação

1. Aplique as migrações `202609110001_recipe_cover_quota.sql` e `202609110002_recipe_cover_limit_10.sql` no Supabase, nessa ordem.
2. Use uma conta Cloudflare no **Workers Free**, com token restrito à conta e permissões Workers AI Read e Workers AI Edit (ou use o modelo “Create a Workers AI API Token” no painel).
3. Configure somente no backend: `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN`,
   além dos existentes `SUPABASE_URL`,
   `SUPABASE_PUBLISHABLE_KEY` e `MESA_API_KEY`.
4. Após confirmar Workers Free, configure `MESA_COVERS_FREE_PLAN_CONFIRMED=true`.
5. Publique o backend e teste uma geração com usuário autenticado.

Não coloque o token Cloudflare no aplicativo. Sem a configuração,
a geração retorna indisponível, sem chamar o provedor. Não é necessário migrar a hospedagem para Cloudflare.

Limites iniciais: 10 tentativas por usuário/dia e 100 no total/dia, renovados à meia-noite UTC.
Reservas são atômicas no Postgres e feitas antes da chamada; falhas e descartes contam,
pois podem consumir processamento. Não há repetição automática. A cota Cloudflare é
compartilhada com outros usos da conta. O plano Free bloqueia ao esgotar os 10.000 neurons;
o opt-in de configuração não detecta mudanças posteriores de plano. Mantenha Workers Free.
Modelo fixo: FLUX.1 Schnell, 4 etapas. Valores verificados em 11/09/2026:
https://developers.cloudflare.com/workers-ai/platform/pricing/

A imagem segue a persistência local existente de `Recipe.imageData`. O sincronizador atual
não envia fotos de receitas ao Supabase; a capa ainda não acompanha a receita em outro aparelho.
