#!/usr/bin/env bash
# Checks that the security settings are really in force, not just written down.
# Start the stack first:  docker compose up -d --build --wait

failed=0
check() { # what, expected, actual
    if [ "$2" = "$3" ]; then
        echo "ok    $1"
    else
        echo "FAIL  $1 (expected '$2', got '$3')"
        failed=1
    fi
}
in_jenkins() { docker exec jenkins-controller "$@"; }

certs=/certs/client
api=https://docker:2376/version

check "Jenkins answers on this computer" \
    200 "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/login)"
check "Jenkins is not reachable from other computers" \
    127.0.0.1:8080 "$(docker port jenkins-controller 8080)"
check "Jenkins runs as user 1000, not as root" \
    1000 "$(in_jenkins id -u)"
check "Jenkins is not a privileged container" \
    false "$(docker inspect -f '{{.HostConfig.Privileged}}' jenkins-controller)"
check "The Docker socket of this computer is not shared" \
    0 "$(docker inspect -f '{{range .Mounts}}{{println .Source}}{{end}}' jenkins-controller jenkins-docker | grep -c docker.sock)"
check "The Docker API for builds is not published" \
    "" "$(docker port jenkins-docker)"
check "The Docker API refuses a client without a certificate" \
    000 "$(in_jenkins curl -sk -o /dev/null -w '%{http_code}' $api)"
check "The Docker API accepts the Jenkins certificate" \
    200 "$(in_jenkins curl -s -o /dev/null -w '%{http_code}' --cacert $certs/ca.pem --cert $certs/cert.pem --key $certs/key.pem $api)"
check "Jenkins cannot change the certificates" \
    false "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/certs/client"}}{{.RW}}{{end}}{{end}}' jenkins-controller)"
check "Jenkins can run a build container" \
    hello "$(in_jenkins docker run --rm alpine echo hello)"
check "Builds do not see the containers of this computer" \
    0 "$(in_jenkins docker ps -q | wc -l | tr -d ' ')"

exit $failed
