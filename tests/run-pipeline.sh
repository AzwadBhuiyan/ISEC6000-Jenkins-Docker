#!/usr/bin/env bash
# Lets this Jenkins run the real pipeline of the sample app, from checkout to image, without publishing it.
# Used by the GitHub workflow, on a stack started with docker-compose.test.yml.
set -euo pipefail

in_jenkins() { docker exec -i jenkins-controller "$@"; }
cli() { in_jenkins java -jar /tmp/jenkins-cli.jar -http -s http://localhost:8080/ "$@"; }
wait_for_jenkins() {
    for _ in $(seq 60); do
        in_jenkins curl -fsS -o /dev/null http://localhost:8080/login 2>/dev/null && return
        sleep 3
    done
    echo "Jenkins did not start" && exit 1
}

echo "Installing the plugins the pipeline needs"
in_jenkins jenkins-plugin-cli --plugins workflow-aggregator docker-workflow git ws-cleanup > /dev/null
docker restart jenkins-controller > /dev/null
wait_for_jenkins

in_jenkins curl -fsS -o /tmp/jenkins-cli.jar http://localhost:8080/jnlpJars/jenkins-cli.jar
echo "Jenkins $(cli version)"
cli create-job sample-app < "$(dirname "$0")/job.xml"
cli build sample-app -p PUBLISH=false -s -v
