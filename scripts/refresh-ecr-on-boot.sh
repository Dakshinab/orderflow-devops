#!/bin/bash
until /usr/local/bin/k3s kubectl get nodes >/dev/null 2>&1; do sleep 5; done
/usr/local/bin/refresh-ecr-secret.sh
