#!/usr/bin/perl
# Move what plays to another room (item 168, issue #473; ApiZones.pm _transfer). Lyrion's sync is the ASKING player's
# group taking the other in, stopping it if its own group played and giving it the group's list (Commands.pm
# syncCommand, StreamingController.pm sync/unsync); a leaver keeps a copy of the list and stops. The stand-in below plays
# those rules, and the move must leave the new room playing the old room's list at its place, the old room stopped.
use strict;
use warnings;
no warnings qw(redefine once);
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

BEGIN {
	$INC{$_} = 1 for map { "Plugins/MallardHelper/$_.pm" } qw(Album Albums Index Store Zones Phones);
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
my (%P, @asked);
sub room { my ($id, %o) = @_; $P{$id} = bless { id => $id, list => [], index => 0, mode => 'stop', group => $id, %o }, 'Room' }
sub members { my $g = shift; grep { $_->{group} eq $g } values %P }
package Plugins::MallardHelper::Album; use constant TRACK_TAGS => 'acdeu';
package Room; sub id { $_[0]{id} }
package Slim::Player::Client; sub getClient { $P{ $_[0] } }
package Slim::Control::Request;
sub executeRequest {
	my ($c, $cmd) = @_;
	push @asked, "$c->{id} @$cmd";
	return unless $cmd->[0] eq 'sync';
	if ($cmd->[1] eq '-') {   # leaves with a copy of the list, stopped; the rest play on
		my @rest = grep { $_ != $c } main::members($c->{group});
		$c->{group} = $c->{id}; $c->{mode} = 'stop';
		if (@rest && !grep { $_->{group} eq $_->{id} } @rest) { $_->{group} = $rest[0]{id} for @rest }
		return 1;
	}
	my $b = $P{ $cmd->[1] } or return;
	$b->{mode} = 'stop';   # stopped if it played; taken into the asker's group with the asker's list, place and mode
	$b->{group} = $c->{group};
	@$b{qw(list index mode)} = ([ @{ $c->{list} } ], $c->{index}, $c->{mode});
	1;
}
package main;

require Plugins::MallardHelper::ApiZones;
my $move = Plugins::MallardHelper::ApiZones->can('_transfer');
my @said; my $done = sub { @said = @_ };

room('aa', list => [qw(t1 t2 t3 t4)], index => 1, mode => 'play');
room('bb');
$move->({ from_zone => 'aa', to_zone => 'bb' }, $done);
ok('answered', $said[0] == 200 && $said[1]{ok});
ok('the new room plays the old room\'s list at its place', $P{bb}{mode} eq 'play' && "@{ $P{bb}{list} }" eq 't1 t2 t3 t4' && $P{bb}{index} == 1);
ok('the old room stopped', $P{aa}{mode} eq 'stop');
ok('neither room is left in a group', $P{aa}{group} eq 'aa' && $P{bb}{group} eq 'bb');
ok('the playing room asked: it takes the new one in, then leaves', "@asked" eq 'aa sync bb aa sync -');

@asked = ();
$move->({ from_zone => 'aa', to_zone => 'aa' }, $done);
ok('the same room: nothing asked', !@asked && $said[1]{noop});
$move->({ from_zone => 'aa', to_zone => 'zz' }, $done);
ok('a room that isn\'t there: 404, nothing asked', $said[0] == 404 && !@asked);
$move->({ from_zone => 'aa' }, $done);
ok('no new room: 400', $said[0] == 400);

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
