#!/usr/bin/env bash
# Ciclo completo de 15 passos (equivalente a bancada de testes), contra a API em $BASE.
# Uso: BASE=http://localhost:8090/api/v1 ./scripts/smoke.sh
set -u
BASE="${BASE:-http://localhost:8090/api/v1}"
RUN="$(date +%s)$RANDOM"
PASS=0; FAIL=0
ok()   { echo "OK   $1"; PASS=$((PASS+1)); }
bad()  { echo "FAIL $1 -> $2"; FAIL=$((FAIL+1)); }
# req METHOD PATH [TOKEN] [BODY]  -> define CODE e BODY_OUT
req() {
  local m=$1 p=$2 t=${3:-} b=${4:-} args=(-s -o /tmp/smoke_body -w '%{http_code}' -X "$1" "$BASE$2" -H 'Content-Type: application/json')
  [ -n "$t" ] && args+=(-H "Authorization: Bearer $t")
  [ -n "$b" ] && args+=(-d "$b")
  CODE=$(curl "${args[@]}"); BODY_OUT=$(cat /tmp/smoke_body)
}
expect() { # nome codigo-esperado
  [ "$CODE" = "$2" ] && ok "$1 ($CODE)" || bad "$1" "esperado $2, veio $CODE: $BODY_OUT"
}
problem() { # confere ProblemDetail e o sufixo do type exigido pela bancada: problem NOME SUFIXO
  echo "$BODY_OUT" | jq -e --arg s "${2:-}" '.type and .title and .status and (.type|endswith($s))' >/dev/null 2>&1 && ok "$1 ProblemDetail (type ...$2)" || bad "$1" "ProblemDetail invalido: $BODY_OUT"
}

req GET /info; expect "1 info" 200
[ "$(echo "$BODY_OUT" | jq -r .status)" = OK ] && ok "1b info.status = OK" || bad "1b" "info.status != OK: $BODY_OUT"
PROV="prov$RUN@teste.com"; CLI="cli$RUN@teste.com"; PW="Senha1234"
req POST /auth/register "" "{\"fullName\":\"Prestador Teste\",\"email\":\"$PROV\",\"password\":\"$PW\",\"role\":\"PROVIDER\"}"; expect "2 registro prestador" 201
req POST /auth/register "" "{\"fullName\":\"Cliente Teste\",\"email\":\"$CLI\",\"password\":\"$PW\",\"role\":\"CLIENT\"}"; expect "3 registro cliente" 201
req POST /auth/login "" "{\"email\":\"$PROV\",\"password\":\"$PW\"}"; expect "4 login prestador" 200; PT=$(echo "$BODY_OUT" | jq -r .accessToken)
req POST /auth/login "" "{\"email\":\"$CLI\",\"password\":\"$PW\"}"; expect "5 login cliente" 200; CT=$(echo "$BODY_OUT" | jq -r .accessToken)
req POST /services "$PT" '{"title":"Instalacao eletrica","description":"Tomadas e fiacao","price":150.00,"category":"ELETRICA"}'; expect "6 publicar servico" 201; SID=$(echo "$BODY_OUT" | jq -r .id)
req POST /service-requests "$CT" "{\"serviceId\":$SID,\"notes\":\"Apto 302\"}"; expect "7 contratar (PENDING)" 201; OID=$(echo "$BODY_OUT" | jq -r .id)
[ "$(echo "$BODY_OUT" | jq -r .status)" = PENDING ] && ok "7b status PENDING" || bad "7b" "status != PENDING"
req PATCH /service-requests/$OID/status "$PT" '{"status":"ACCEPTED"}'; expect "8 aceitar" 200
req PATCH /service-requests/$OID/status "$PT" '{"status":"IN_PROGRESS"}'; expect "9 iniciar" 200
req PATCH /service-requests/$OID/status "$PT" '{"status":"COMPLETED"}'; expect "10 concluir" 200
req POST /service-requests/$OID/reviews "$CT" '{"rating":5,"comment":"Excelente"}'; expect "11 avaliar" 201
req GET /services/$SID/reviews; expect "12 avaliacoes publicas" 200
req POST /services "" '{"title":"Teste","price":10,"category":"OUTROS"}'; expect "13 sem token = 401" 401; problem "13" unauthorized
req POST /services "$CT" '{"title":"Nao pode","price":10,"category":"OUTROS"}'; expect "14 cliente publicar = 403" 403; problem "14" forbidden
req PATCH /service-requests/$OID/status "$PT" '{"status":"PENDING"}'; expect "15 COMPLETED->PENDING = 409" 409; problem "15" invalid-transition

echo "== $PASS ok / $FAIL falhas =="
[ "$FAIL" -eq 0 ]
