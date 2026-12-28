#!/bin/bash
# Temporary: do.sh FUNCTION [words] : one of the helpers of the shell, for safari.py
source "$PWD/.github/app-test/lib.sh" >/dev/null 2>&1; Z="$PWD/.github/app-test/zones/${ZONE:-proof-hush}"; source "$Z/common.sh"; "$@"
