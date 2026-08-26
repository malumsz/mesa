# Mesa

Aplicativo de receitas em SwiftUI com criação manual, persistência local em SwiftData e importação de receitas a partir de vídeos do YouTube usando IA.

## Arquitetura

```text
App iOS (SwiftUI + SwiftData)
        |
        | HTTPS + X-API-Key
        v
Backend FastAPI (Vercel)
        |
        v
Gemini API (processamento do vídeo)
```

- O SwiftData guarda receitas, ingredientes e instruções localmente no iPhone.
- O backend protege a chave do Gemini: ela nunca fica dentro do app.
- A `MESA_API_KEY` identifica as chamadas feitas pelo app ao backend.
- O projeto deve permanecer nos planos gratuitos. Não habilite faturamento automático.

## Configuração do backend

1. Crie `backend/.env` a partir de `backend/.env.example`.
2. Preencha `GEMINI_API_KEY`, `GEMINI_MODEL` e `MESA_API_KEY`.
3. Na Vercel, configure as mesmas variáveis em **Settings > Environment Variables**.
4. Nunca publique o arquivo `.env`.

Para executar localmente:

```bash
python -m venv backend/.venv
source backend/.venv/bin/activate
pip install -r requirements.txt
uvicorn backend.main:app --reload
```

## Configuração do app iOS

1. Copie `mesa/Configuration/BackendConfiguration.swift.example`.
2. Renomeie a cópia para `BackendConfiguration.swift`.
3. Informe a URL pública da Vercel e a mesma `MESA_API_KEY` usada no backend.
4. Abra `mesa.xcodeproj` e execute o app pelo Xcode.

O arquivo `BackendConfiguration.swift` real é ignorado pelo Git. O arquivo `.example` contém apenas valores fictícios e pode ser versionado.

## O que já funciona

- criação, edição e exclusão de receitas;
- favoritos;
- persistência local com SwiftData;
- migração automática do antigo arquivo JSON;
- importação de vídeos do YouTube pelo backend;
- validação de links e prevenção de duplicatas;
- tratamento de falta de internet, indisponibilidade e cota gratuita esgotada;
- cancelamento da importação;
- layout adaptável para cards, tags e detalhes;
- estrutura preparada para localização em português e inglês.

## Testes

Backend:

```bash
python -m unittest backend/test_main.py
```

App:

```bash
xcodebuild -project mesa.xcodeproj -scheme mesa -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

## Segurança

- Nunca coloque `GEMINI_API_KEY` no código Swift.
- Nunca envie `.env`, `.vercel` ou `BackendConfiguration.swift` para um repositório.
- Uma chave incluída em um app distribuído pode ser extraída. A `MESA_API_KEY` reduz acessos acidentais, mas não substitui autenticação de usuários em um produto público.
- Este projeto é destinado a poucas pessoas; se o público crescer, a autenticação deverá ser reavaliada.

## Limites gratuitos

A importação depende das cotas gratuitas atuais da Vercel e do Gemini. Quando a cota do Gemini termina, o app desabilita novas importações e informa que é necessário aguardar a renovação do ciclo. Antes de trocar serviços ou planos, confirme que não existe cobrança obrigatória.
