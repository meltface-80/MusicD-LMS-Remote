#!/usr/bin/perl
# A Qobuz album named as Lyrion knows it (item 281; ApiStreamingLib.pm findId): a row with its own token is read through
# the engine, its first track's qobuz://<id> asked of Lyrion's Qobuz plugin (`mallard track`), and that album id used —
# names (search, then purchases) only when the plugin can't say.
use strict;
use warnings;
use utf8;
use FindBin;
binmode STDOUT, ':utf8';

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

BEGIN {
	$INC{$_} = 1 for map { "Plugins/MallardHelper/$_.pm" } qw(ApiApps ApiQobuz Ask Index QobuzMenu);
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
package Plugins::MallardHelper::Ask; our @ASKED; our %ANSWER; sub ask { my (undef, $cmd, $cb) = @_; push @ASKED, join(' ', @$cmd); $cb->($ANSWER{ $cmd->[1] }) }
package Plugins::MallardHelper::ApiApps; our $MENU; our @BROWSED; sub browse { my ($token, $pid, $s, $n, $cb) = @_; push @BROWSED, "$token $pid"; $cb->($MENU) }
package FakeClient; sub id { 'aa:bb' }
package main;
require Plugins::MallardHelper::ApiStreamingLib;
my $client = bless {}, 'FakeClient';

sub find { my $a = shift; my $done; Plugins::MallardHelper::ApiStreamingLib::findId($a, $client, sub { $done = 1 }, 1); return $done }

# Guardians of the Galaxy, opened from My Purchases: its tracks name their album
$Plugins::MallardHelper::ApiApps::MENU = { rows => [ { title => 'Play all' }, { title => 'Hooked on a Feeling', url => 'qobuz://20541734.flac' } ] };
%Plugins::MallardHelper::Ask::ANSWER = (track => { album_id => '0050087306574', album => 'Guardians of the Galaxy' }, search => { count => 0, albums_loop => [] }, purchases => { count => 0, albums_loop => [] });
my $a = { service => 'qobuz', title => 'Guardians of the Galaxy: Awesome Mix Vol. 1', artist => 'Various Artists', go => 'tok-1' };
ok('the answer came', find($a));
ok('the album is Lyrion\'s own id for it', ($a->{id} // '') eq '0050087306574');
ok('read through the row\'s token, with the player', "@Plugins::MallardHelper::ApiApps::BROWSED" eq 'tok-1 aa:bb');
ok('the first track asked of Lyrion\'s Qobuz plugin, no search', "@Plugins::MallardHelper::Ask::ASKED" eq 'mallard track service:qobuz id:20541734');

# the plugin can't say: the names, as before
@Plugins::MallardHelper::Ask::ASKED = ();
$Plugins::MallardHelper::Ask::ANSWER{track} = { error => 'Qobuz did not say' };
$Plugins::MallardHelper::Ask::ANSWER{search} = { count => 1, albums_loop => [ { id => '99', title => 'Another Record', artist => 'Somebody' } ] };
my $b = { service => 'qobuz', title => 'Another Record', artist => 'Somebody', go => 'tok-2' };
find($b);
ok('Lyrion silent → found by its names', ($b->{id} // '') eq '99');
ok('asked the track first, then searched', $Plugins::MallardHelper::Ask::ASKED[0] =~ /^mallard track / && $Plugins::MallardHelper::Ask::ASKED[1] =~ /^mallard search /);

# a row with no Qobuz track in it, and no artist: nothing is guessed
@Plugins::MallardHelper::Ask::ASKED = ();
$Plugins::MallardHelper::ApiApps::MENU = { rows => [ { title => 'Nothing here', url => 'tidal://123' } ] };
my $c = { service => 'qobuz', title => 'Lonely', go => 'tok-3' };
find($c);
ok('no track, no artist → no id and nothing asked', !defined $c->{id} && !@Plugins::MallardHelper::Ask::ASKED);

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
