#!/usr/bin/env bash
# Recebe do painel as credenciais ja cifradas e grava no arquivo da AWS.
# A chave que abre fica fora do Obsidian e e trocada cada vez que a ponte liga.
. "$(dirname "$0")/comum.sh"
umask 077
COFRE="$TIME/cofre"; PRIV="$HOME/.workdash/ponte.pem"
CRED="$HOME/.aws/credentials"
[ -n "$AWS_SHARED_CREDENTIALS_FILE" ] && CRED="$(cygpath -u "$AWS_SHARED_CREDENTIALS_FILE")"
case "$1" in
  preparar)
    mkdir -p "$COFRE/pedidos" "$COFRE/status" "$HOME/.workdash"
    rm -f "$COFRE"/pedidos/*.json
    openssl genpkey -quiet -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out "$PRIV" 2>/dev/null || exit 1
    pub="$(openssl pkey -in "$PRIV" -pubout -outform DER | base64 -w0)"
    printf '{"spki":"%s"}' "$pub" > "$COFRE/chave.json"
    exit 0 ;;
  limpar) rm -f "$PRIV" "$COFRE/chave.json"; exit 0 ;;
  gravar) ;;
  *) exit 1 ;;
esac
p="$(cat)"; perfil="$(campo "$p" perfil)"; conta="$(campo "$p" conta)"; cert="$(campo "$p" cert)"; ca="$(campo "$p" ca)"
[[ "$perfil" =~ ^[A-Za-z0-9_-][A-Za-z0-9._-]{0,63}$ ]] || exit 1
resposta() { # gravou conferiu codigo conta
  printf '{"gravou":%s,"conferiu":%s,"codigo":"%s","conta":"%s","em":"%(%Y-%m-%dT%H:%M)T"}' "$1" "$2" "$3" "$4" -1 > "$COFRE/status/$perfil.json"
}
re='"partes":\[([^]]*)\]'; [[ "$p" =~ $re ]] || { resposta false false formato ""; exit 1; }
partes="${BASH_REMATCH[1]//\"/}"; claro=""
IFS=, read -ra lista <<< "$partes"
for x in "${lista[@]}"; do
  y="$(printf %s "$x" | base64 -d 2>/dev/null | openssl pkeyutl -decrypt -inkey "$PRIV" -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 -pkeyopt rsa_mgf1_md:sha256 2>/dev/null; echo .)"
  claro+="${y%.}"
done
{ read -r id; read -r segredo; read -r token; } <<< "$claro"
if [[ ! "$id" =~ ^[A-Z0-9]{16,128}$ || ! "$segredo" =~ ^[A-Za-z0-9/+=]{20,200}$ || ! "$token" =~ ^[A-Za-z0-9/+=_-]+$ ]] || (( ${#token} < 20 || ${#token} > 8192 )); then resposta false false formato ""; exit 1; fi
# troca so as tres chaves deste perfil; o resto do arquivo fica como esta
mkdir -p "$(dirname "$CRED")"
trava="$CRED.workdash-trava"
for _ in 1 2 3 4 5 6 7 8 9 10; do mkdir "$trava" 2>/dev/null && travou=1 && break; sleep 1; done
[ "$travou" = 1 ] || { resposta false false ocupado ""; exit 1; }
tmp="$CRED.workdash-tmp"; trap 'rm -f "$tmp"; rmdir "$trava" 2>/dev/null' EXIT
novas() { printf 'aws_access_key_id = %s\naws_secret_access_key = %s\naws_session_token = %s\n' "$id" "$segredo" "$token"; }
{
  dentro=0; achou=0; chave='^[[:space:]]*(aws_access_key_id|aws_secret_access_key|aws_session_token)[[:space:]]*='; secao='^[[:space:]]*\[[[:space:]]*([^]]*[^][:space:]])[[:space:]]*\]'
  if [ -f "$CRED" ]; then
    while IFS= read -r l || [ -n "$l" ]; do
      l="${l%$'\r'}"
      if [[ "$l" =~ $secao ]]; then
        dentro=0; printf '%s\n' "$l"
        if [ "${BASH_REMATCH[1]}" = "$perfil" ]; then dentro=1; [ $achou = 0 ] && novas; achou=1; fi
      elif [ $dentro = 1 ] && [[ "$l" =~ $chave ]]; then :
      else printf '%s\n' "$l"; fi
    done < "$CRED"
  fi
  if [ $achou = 0 ]; then printf '\n[%s]\n' "$perfil"; novas; fi
} > "$tmp" && mv -f "$tmp" "$CRED" || { resposta false false gravar ""; exit 1; }
rmdir "$trava"; trap - EXIT; unset segredo token claro
# confere na AWS se o acesso funciona e se e a conta certa
command -v aws > /dev/null || { resposta true false semcli ""; exit 0; }
op=(); [ "$cert" = sem ] && op+=(--no-verify-ssl); [ "$cert" = ca ] && [ -n "$ca" ] && op+=(--ca-bundle "$ca")
saida="$(env -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN AWS_PAGER= timeout 40 aws sts get-caller-identity --profile "$perfil" --region us-east-1 --query Account --output text "${op[@]}" 2>&1)"
num="$(printf %s "$saida" | tr -d '\r' | grep -oE '^[0-9]{12}$' | head -1)"
if [ -n "$num" ]; then
  if [ -n "$conta" ] && [ "$conta" != "$num" ]; then resposta true false outraconta "$num"; else resposta true true ok "$num"; fi
elif [[ "$saida" == *SSL* || "$saida" == *ertificate* ]]; then resposta true false certificado ""
elif [[ "$saida" == *Token* || "$saida" == *Signature* ]]; then resposta true false recusada ""
else resposta true false semresposta ""; fi
