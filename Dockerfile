FROM swipl:11.0.2

RUN useradd --system --create-home --shell /usr/sbin/nologin dx

WORKDIR /app

COPY prolog ./prolog
COPY data/seed ./data/seed

USER dx

EXPOSE 8080

CMD ["swipl", "prolog/server.pl", "--host=all", "--port=8080", "--kb=data/toy/toy_kb.pl"]
