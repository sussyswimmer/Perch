# certificates for the stand-in, in the folder given
cd "$1"
printf '[req]\ndistinguished_name=d\nprompt=no\nx509_extensions=ca\n[d]\nCN=Test CA\n[ca]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n' > ca.cnf
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 300 -sha256 -config ca.cnf 2>&1 | grep -i error
printf '[req]\ndistinguished_name=d\nprompt=no\n[d]\nCN=api.anthropic.com\n' > s.cnf
openssl req -newkey rsa:2048 -nodes -keyout s.key -out s.csr -config s.cnf 2>&1 | grep -i error
printf 'subjectAltName=DNS:api.anthropic.com\nextendedKeyUsage=serverAuth\nkeyUsage=critical,digitalSignature,keyEncipherment\nbasicConstraints=CA:FALSE\nauthorityKeyIdentifier=keyid\nsubjectKeyIdentifier=hash\n' > s.ext
openssl x509 -req -in s.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out s.pem -days 300 -sha256 -extfile s.ext 2>&1 | grep -i error
