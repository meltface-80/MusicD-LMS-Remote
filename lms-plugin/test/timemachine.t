#!/usr/bin/perl
# Audio Time-Machine on Home (item 311; TimeMachine.pm, ApiTimeMachine.pm): its ways to play as tiles, the one playing, a
# note while its date index is not ready, and the command each tap sends, on stand-ins for Lyrion's dispatcher: a Lyrion
# without the plugin is `have: false` and is never asked.
use strict;
use warnings;
use FindBin;
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

# ---- Lyrion, stood in ----------------------------------------------------------------------------------------------------
our (%HAS, @SENT, %ANSWER);
BEGIN {
	package FakeReq;
	sub new { my ($c, %a) = @_; bless {%a}, $c }
	sub isStatusError { $_[0]{err} }
	sub getResult { $_[0]{res}{ $_[1] } }
	sub getResults { $_[0]{res} }
	package Slim::Player::Client;
	sub getClient { $_[0] eq 'p1' ? bless({}, 'FakeClient') : undef }
	package Slim::Control::Request;
	sub executeRequest {
		my ($c, $words) = @_;
		if ($words->[0] eq 'can') { my @w = @$words[1 .. $#$words - 1]; return FakeReq->new(res => { _can => ($HAS{ $w[0] } ? 1 : 0) }) }
		push @SENT, join ' ', @$words;
		return FakeReq->new(res => $ANSWER{ $words->[0] . ' ' . ($words->[1] // '') } || {});
	}
	package Plugins::MallardHelper::Ask;
	$INC{'Plugins/MallardHelper/Ask.pm'} = 1;
	sub ask { my ($c, $words, $cb) = @_; my $r = Slim::Control::Request::executeRequest($c, $words); $cb->($r->getResults) }
	package main;
}
use Plugins::MallardHelper::TimeMachine;
use Plugins::MallardHelper::ApiTimeMachine;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
sub call { my ($fn, $q, $id) = @_; my @got; $fn->($q, sub { @got = @_ }, $id); return @got }   # a handler is (q, done, id)

my $TM = 'Plugins::MallardHelper::TimeMachine';
my $now = 1797206400 + 12 * 3600;   # 14 Dec 2026, midday
{ no strict 'refs';
my $t = &{"${TM}::tiles"}($now);
ok('tiles: On This Day, Drift, the five stations, a random chart', join(',', map { $_->{id} } @$t) eq 'otd,drift,pirate_60s,radio_70s,fm_80s,radio_90s,radio_00s,chart');
my @lt = localtime($now);   # 14 December in any zone within ±11 hours
ok('tiles: On This Day names today', $t->[0]{subtitle} eq "Released on $lt[3] " . (qw(January February March April May June July August September October November December))[$lt[4]] && ($lt[3] != 14 || $t->[0]{subtitle} eq 'Released on 14 December'));
ok('tiles: every one titled', !grep { !length $_->{title} || !length $_->{subtitle} } @$t);
my %W = (otd => 'otd_play', drift => 'drift_play', chart => 'random', stop => 'stop', fm_80s => 'station station:fm_80s');
ok("words: $_ is `$W{$_}`", join(' ', @{ &{"${TM}::words"}($_) }) eq $W{$_}) for sort keys %W;
ok('words: anything else is nothing', !defined &{"${TM}::words"}('reindex') && !defined &{"${TM}::words"}('station:fm_80s') && !defined &{"${TM}::words"}(undef) && !defined &{"${TM}::words"}({}));
my $o = &{"${TM}::out"}(1, { mode => 'on_this_day', index_status => 'ok' }, $now);
ok('out: the one playing, no note when the index is ready', ${ $o->{have} } && $o->{active} eq 'otd' && !defined $o->{note} && @{ $o->{tiles} } == 8);
ok('out: a station playing is "station"', &{"${TM}::out"}(1, { mode => 'station' })->{active} eq 'station');
ok('out: ...the one started here by name', &{"${TM}::out"}(1, { mode => 'station' }, $now, 'fm_80s')->{active} eq 'fm_80s' && &{"${TM}::out"}(1, { mode => 'drift' }, $now, 'fm_80s')->{active} eq 'drift');
ok('out: nothing playing', !defined &{"${TM}::out"}(1, { mode => 'none', index_status => 'ok' })->{active});
ok('out: the index not built says so', &{"${TM}::out"}(1, { index_status => 'none' })->{note} =~ /hasn\x{2019}t dated your library/);
ok('out: the index building says so', &{"${TM}::out"}(1, { index_status => 'running' })->{note} =~ /still dating/);
my $no = &{"${TM}::out"}(0, { mode => 'drift', index_status => 'none' });
ok('out: no plugin: have false, no tiles, nothing playing, no note', !${ $no->{have} } && !@{ $no->{tiles} } && !defined $no->{active} && !defined $no->{note});
}

# ---- the routes -------------------------------------------------------------------------------------------------------------
%HAS = (audiotimemachine => 1);
%ANSWER = ('audiotimemachine status' => { mode => 'drift', index_status => 'ok' });
my ($st, $out) = call(\&Plugins::MallardHelper::ApiTimeMachine::_get, {}, 'p1');
ok('GET: as Audio Time-Machine says', $st == 200 && ${ $out->{have} } && $out->{active} eq 'drift' && @{ $out->{tiles} } == 8);
%HAS = (); @SENT = ();
($st, $out) = call(\&Plugins::MallardHelper::ApiTimeMachine::_get, {}, 'p1');
ok('GET: no plugin: have false, never asked', $st == 200 && !${ $out->{have} } && !@SENT);
($st) = call(\&Plugins::MallardHelper::ApiTimeMachine::_get, {}, 'nobody');
ok('GET: a player Lyrion doesn\'t know', $st == 404);

%HAS = (audiotimemachine => 1);
my %TAP = (otd => 'audiotimemachine otd_play', radio_90s => 'audiotimemachine station station:radio_90s', stop => 'audiotimemachine stop', chart => 'audiotimemachine random');
for my $id (sort keys %TAP) {
	@SENT = ();
	($st) = call(\&Plugins::MallardHelper::ApiTimeMachine::_set, { play => $id }, 'p1');
	ok("POST $id sends `$TAP{$id}`", $st == 200 && "@SENT" eq $TAP{$id});
}
%ANSWER = ('audiotimemachine status' => { mode => 'station' });
call(\&Plugins::MallardHelper::ApiTimeMachine::_set, { play => 'radio_90s' }, 'p1');
($st, $out) = call(\&Plugins::MallardHelper::ApiTimeMachine::_get, {}, 'p1');
ok('GET: the station started here is the one lit', $out->{active} eq 'radio_90s');
@SENT = ();
($st) = call(\&Plugins::MallardHelper::ApiTimeMachine::_set, { play => 'reindex' }, 'p1');
ok('POST: a command Mallard doesn\'t offer is refused, nothing sent', $st == 400 && !@SENT);
%HAS = ();
($st) = call(\&Plugins::MallardHelper::ApiTimeMachine::_set, { play => 'otd' }, 'p1');
ok('POST: a Lyrion without the plugin: 503, nothing sent', $st == 503 && !@SENT);

print "\n$pass/" . ($pass + $fail) . " time-machine tests passed.\n";
exit($fail ? 1 : 0);
