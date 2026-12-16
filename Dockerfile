FROM dart:stable
WORKDIR /srv
COPY . .
RUN dart pub get && dart test
ENV PORTA=8080 DADOS_CAMINHO=/dados/financas.json
EXPOSE 8080
CMD ["dart","run","bin/server.dart"]
