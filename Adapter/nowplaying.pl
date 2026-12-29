#!/usr/bin/perl
# Loads libNowPlaying.dylib and hands control to it. See NowPlaying.m.
use strict;
use warnings;
use DynaLoader;
my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
my $sym = DynaLoader::dl_find_symbol($lib, "freedot_run") or die "freedot_run not found";
DynaLoader::dl_install_xsub("main::freedot_run", $sym);
main::freedot_run();
