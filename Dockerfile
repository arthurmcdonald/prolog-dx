FROM swipl:11.0.2

WORKDIR /app

COPY . .

EXPOSE 8080

CMD ["swipl", "prolog/server.pl", "--port=8080", "--kb=data/toy/toy_kb.pl"]
