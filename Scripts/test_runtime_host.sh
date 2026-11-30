#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
case "$(uname -s)" in Darwin) linkflag=-dynamiclib;; Linux) linkflag=-shared;; *) exit 2;; esac
tag=0
for letter in A B C; do
  tag=$((tag+1))
  name="RuntimeProbe$letter"
  mkdir -p "$root/$name.framework"
  clang "$linkflag" -fPIC -fvisibility=hidden -DPROBE_TAG="$tag" Runtime/probe.c -o "$root/$name.framework/$name"
done
swiftc Launcher/RuntimeProbe.swift Tests/Runtime/main.swift -o "$root/probe-test"
"$root/probe-test" "$root"
