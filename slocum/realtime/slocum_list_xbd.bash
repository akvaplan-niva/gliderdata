#!/bin/bash
for f in "$@/"*.*bd; do
  if [ -f "$f" ]; then
    b="${f##*/}"
    xba="${b%bd}ba"
    echo "$xba"
  fi
done