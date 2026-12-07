package Plugins::MallardHelper::Slices;

# WORK IN TIME SLICES (bug-list item 276f). Lyrion runs on ONE thread: a job that holds it for a second holds every
# player's stream, every screen's answer and Lyrion's own web pages for that second. A long job is therefore a list of
# STEPS run a slice at a time: each slice works until BUDGET has passed (measured, so a Raspberry Pi and a desktop both
# give the thread back after the same time), then the next slice runs in a timer of its own, after whatever else Lyrion
# had waiting (and never inside Lyrion's own nested work: Nested.pm).
#   run($name, \@steps, $done)   each step is called as $step->($deadline) and answers 1 while it has more to do (it
#                                stopped for the deadline), 0 when finished. $done->(1) once all are done; a step that
#                                dies ends the run: $done->(0, $error). The diagnostic log (tag "perf") gets the run's
#                                slices, its longest slice and its whole time.
#   each(\@list, $fn)            a step that calls $fn on each item in turn, stopping at the deadline
#   whole($fn)                   a step that calls $fn once (work that can't be cut: keep it short)
#   chain(@steps)                several steps as one
#   lazy($make)                  a step made by [make] when it is first reached (each() over a list an earlier step made)
# A run's steps own what they touch until $done: nothing else may change it meanwhile (Index.pm builds a NEW index and
# swaps it in at the end; a run that finds the world moved on drops its work).

use strict;
use Time::HiRes;
use Plugins::MallardHelper::Nested;

use constant BUDGET => 0.03;   # seconds a slice may hold Lyrion's thread

my $log;
sub init { $log = shift }

our $NOW = \&Time::HiRes::time;   # a test's clock
sub _now { $NOW->() }
sub now { $NOW->() }   # the clock a step compares with its deadline

# How often each() looks at the clock (every this many items: a look costs a little).
use constant LOOK => 16;

sub each {
	my ($list, $fn) = @_;
	my $i = 0;
	return sub {
		my $deadline = shift;
		while ($i < @$list) {
			$fn->($list->[$i++]);
			return 1 if $i % LOOK == 0 && $i < @$list && _now() >= $deadline;
		}
		return 0;
	};
}

sub whole { my $fn = shift; return sub { $fn->(); 0 } }

# Several steps as one (each after the one before).
sub chain { my @s = @_; my $i = 0; return sub { my $d = shift; while ($i < @s) { return 1 if $s[$i]->($d); $i++ } 0 } }

# A step made when it is first reached ([make] answers the step): for a list an earlier step makes.
sub lazy { my $make = shift; my $step; return sub { ($step ||= $make->())->($_[0]) } }

sub run {
	my ($name, $steps, $done) = @_;
	my @left = @$steps;
	my ($started, $slices, $longest) = (_now(), 0, 0);
	my $tick; $tick = sub {
		return if Plugins::MallardHelper::Nested::later($tick);
		my $from = _now();
		my $deadline = $from + BUDGET;
		my $ok = eval {
			while (@left) {
				last if $left[0]->($deadline);   # more to do: the next slice
				shift @left;
				last if _now() >= $deadline;
			}
			1;
		};
		my $took = _now() - $from;
		$slices++;
		$longest = $took if $took > $longest;
		if ($ok && @left) { Slim::Utils::Timers::setTimer(undef, Time::HiRes::time(), $tick); return }
		undef $tick;
		my $err = $ok ? undef : ($@ || 'unknown');
		my $text = sprintf('%s: %d slices, the longest %.0f ms, %.1f s in all%s', $name, $slices, $longest * 1000, _now() - $started, $err ? " — failed: $err" : '');
		$text =~ s/\s+$//;
		eval { Plugins::MallardHelper::ApiDiagnostics::line($err ? 'warn' : 'info', 'perf', $text) if Plugins::MallardHelper::ApiDiagnostics::on() };
		$log->warn("mallard $text") if $err && $log;
		$done->($ok ? 1 : 0, $err);
	};
	$tick->();
}

1;
