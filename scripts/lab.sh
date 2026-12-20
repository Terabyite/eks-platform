#!/bin/bash
usage() { echo "Usage: $0 up|down|status"; exit 1; }
if [ "$1" = "up" ]; then
    echo "would run terraform apply"
elif [ "$1" = "down" ]; then
    echo "would run terraform destroy"
elif [ "$1" = "status" ]; then
    echo "would check the cluster"
else
    usage
fi