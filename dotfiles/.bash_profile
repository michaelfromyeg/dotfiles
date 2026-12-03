#!/usr/bin/env bash

# Read by login shells; hand interactive ones the full config.
case $- in
*i*) [ -f ~/.bashrc ] && source ~/.bashrc ;;
esac
