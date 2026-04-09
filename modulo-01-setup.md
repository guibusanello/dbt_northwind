# dbt com Northwind

Repositório do curso de dbt utilizando o banco de dados Northwind. O curso foi todo gerado no Claude Code.

As ferramentas utilizadas nesse curso são:

- Claude
- dbt
- Docker
- VSCode
- Git e Github

## Ementa

![alt text](images/ementa.png)

## 1 - Setup do ambiente

### Etapa 1 - Subir o Postgres com Northwind via Docker

Criar o arquivo docker-compose.yml e copiar o código abaixo:

```yaml
version: '3.8'
services:
  postgres:
    image: postgres:16
    container_name: northwind_db
    environment:
      POSTGRES_USER: dbt_user
      POSTGRES_PASSWORD: dbt_pass
      POSTGRES_DB: northwind
    ports:
      - "5432:5432"
    volumes:
      - pgdata:/var/lib/postgresql/data
      - ./northwind.sql:/docker-entrypoint-initdb.d/northwind.sql

volumes:
  pgdata:
```

Depois, baixe o script SQL do Northwind para Postgres. O repositório pthom/northwind_psql no GitHub tem um script SQL simples que popula o banco com o exemplo clássico do Northwind, adaptado para Postgres. Baixe o arquivo:

```bash
curl -o northwind.sql https://raw.githubusercontent.com/pthom/northwind_psql/master/northwind.sql
```

Suba o container:
```bash
docker-compose up -d
```

Teste a conexão:
```bash
docker exec -it northwind_db psql -U dbt_user -d northwind -c "\dt"
```

Esse deve ser o resultado:

![alt text](images/docker_upload_northwind.png)

### Etapa 2 - Instalar o dbt-core com adaptador Postgres

Use o seguinte comando para instalação: python -m pip install dbt-core dbt-postgres. 
Recomendo fortemente usar um virtualenv:
```bash
python3 -m venv dbt-env
source dbt-env/bin/activate
pip install dbt-core dbt-postgres
```

Verifique a instalação:
```bash
dbt --version
```

### Etapa 3 - Inicializar o projeto dbt

```bash
dbt init northwind_analytics
```

O dbt vai perguntar qual adaptador usar — escolha postgres e preencha os dados de conexão. Depois, configure o arquivo ~/.dbt/profiles.yml:
```yaml
northwind_analytics:
  target: dev
  outputs:
    dev:
      type: postgres
      host: localhost
      user: dbt_user
      password: dbt_pass
      port: 5432
      dbname: northwind
      schema: analytics
      threads: 4
```

Entre no diretório do projeto e valide tudo:
```bash
cd northwind_analytics
dbt debug
```

Você quer ver algo como All checks passed! no final. Se a conexão der certo, significa que o dbt está falando com o seu Postgres e você está pronto para o Módulo 2.
A estrutura do projeto criado será algo como:
```bash
northwind_analytics/
├── dbt_project.yml      # Configuração principal do projeto
├── models/              # Onde ficam seus SQLs (o coração do dbt)
├── seeds/               # CSVs que viram tabelas
├── macros/              # Funções Jinja reutilizáveis
├── tests/               # Testes customizados
├── snapshots/           # Captura de mudanças históricas
└── analyses/            # SQLs que não materializam
```
