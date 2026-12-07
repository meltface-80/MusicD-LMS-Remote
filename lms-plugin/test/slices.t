#!/usr/bin/perl
# Work in time slices (item 276f; Slices.pm): a run gives Lyrion's thread back once its slice's time is spent, carries
# on in a timer of its own, ends once with the answer, and a step that dies ends it as a failure. Index.pm builds the
# library's index this way: the index in use answers meanwhile, and the new one is swapped in whole at the end.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

my @timers;
my $clock = 1000;
{ no warnings 'once';
	*Slim::Utils::Timers::setTimer = sub { push @timers, $_[2] };
	*Slim::Utils::Timers::killTimers = sub {};
}
require Plugins::MallardHelper::Slices;
my $S = 'Plugins::MallardHelper::Slices';
{ no warnings "once"; $Plugins::MallardHelper::Slices::NOW = sub { $clock } }

# a list of 1000 items, each costing 1 ms: 30 ms a slice
my @seen;
my @list = 1 .. 1000;
my ($done, $calls, $why) = (undef, 0);
my $made;
$S->can('run')->('test', [
	$S->can('whole')->(sub { push @seen, 'first'; $made = [ 1 .. 100 ] }),
	$S->can('each')->(\@list, sub { push @seen, $_[0]; $clock += 0.001 }),
	$S->can('lazy')->(sub { $S->can('each')->($made, sub { push @seen, "m$_[0]" }) }),
], sub { $done = shift; $why = shift; $calls++ });
ok('the first slice runs at once and stops at its time', @seen > 1 && @seen < 60 && !$calls);
ok('…the rest waits for a timer of its own', @timers == 1);
my $slices = 1;
while (my $t = shift @timers) { $t->(); $slices++ }
ok('every item, in order', join(',', @seen[1 .. 1000]) eq join(',', @list) && $seen[0] eq 'first');
ok('a step made from what an earlier one made', $seen[-1] eq 'm100' && @seen == 1101);
ok('answered once, done', $calls == 1 && $done && !defined $why);
ok('no slice held the thread past its time (30 ms of 1 ms items)', $slices >= 30 && $slices <= 40);

# a step that dies: the run ends, answered once with the error, nothing after it runs
($done, $calls, $why) = (undef, 0);
my $after = 0;
$S->can('run')->('test', [ $S->can('whole')->(sub { die "a bad row\n" }), $S->can('whole')->(sub { $after++ }) ], sub { $done = shift; $why = shift; $calls++ });
$_->() while ($_ = shift @timers);
ok('a step that dies: a failure, with why', $calls == 1 && !$done && $why =~ /a bad row/ && !$after);

# an empty list and nothing at all: done at once
($done, $calls) = (undef, 0);
$S->can('run')->('test', [ $S->can('each')->([], sub {}) ], sub { $done = shift; $calls++ });
ok('nothing to do: done at once, no timer', $done && $calls == 1 && !@timers);

print "\n$pass/" . ($pass + $fail) . " time slice tests passed.\n";
exit($fail ? 1 : 0);
