#!/usr/bin/perl
# timeout.pl SECONDS command...: runs the command in its own process group and kills the whole group when time runs out (exit 124)
use strict; my $s=shift; my $p=fork();
if(!$p){setpgrp(0,0); exec @ARGV; exit 127}
setpgrp($p,$p); my $end=sub{my $c=shift; kill 'TERM',-$p; sleep 2; kill 'KILL',-$p; exit $c};
$SIG{ALRM}=sub{$end->(124)}; $SIG{INT}=sub{$end->(130)}; $SIG{TERM}=$SIG{HUP}=sub{$end->(143)}; alarm $s;
waitpid($p,0); my $r=$?; kill 'KILL',-$p; exit($r&127 ? 128+($r&127) : $r>>8);
