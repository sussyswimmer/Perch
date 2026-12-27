# The copy for the license part, made while other parts run.
LB="$HOME/seat"; mkdir -p "$LB"; swiftc -O $Z/seat.swift -o bin/seat 2>&1 | grep -A3 error:; PUB=$(bin/seat key "$LB")
git -C src show HEAD:Sources/Perch/License.swift > /tmp/License.swift; rsync -a --exclude .git --exclude build src/ "$LB/src/"; cp /tmp/License.swift "$LB/src/Sources/Perch/License.swift"
sed -i '' -e "s|publicKey = Data(base64Encoded: \"[^\"]*\")|publicKey = Data(base64Encoded: \"$PUB\")|" -e 's/withTimeInterval: 3600, repeats: true/withTimeInterval: 4, repeats: true/' "$LB/src/Sources/Perch/License.swift"; sed -i '' 's/^swiftc -O /swiftc -Onone /' "$LB/src/build.sh"
diff /tmp/License.swift "$LB/src/Sources/Perch/License.swift" | grep -c '^>'
( cd "$LB/src" && PERCH_BUILD_DIR="$LB/build" nice -n 10 ./build.sh > /tmp/seat-build.txt 2>&1; echo "built $? $(date +%T)" > /tmp/seat-built ) &
