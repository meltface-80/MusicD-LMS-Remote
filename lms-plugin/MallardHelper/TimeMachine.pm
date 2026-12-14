package Plugins::MallardHelper::TimeMachine;

# AUDIO TIME-MACHINE ON HOME (bug-list item 311; owner, 14 Dec: "I added the separate ATM plugin, but the UI is missing from
# the home screen of mallard"). Audio Time-Machine (meltface-80/Audio-Time-Machine, its own plugin, never touched) plays the
# library by date through its own commands: `audiotimemachine otd_play | drift_play | station station:<id> | random | stop |
# status` (each that plays needs a player). Home's row is a strip of its ways to play; a tap starts one on the room.
# The pure part, held by timemachine.t; ApiTimeMachine.pm asks Lyrion.
#   tiles($now)                    [{ id, title, subtitle }] in the row's order ([now] an epoch: On This Day's date)
#   words($id)                     the command's words after `audiotimemachine` for tile [id] (or "stop"), or undef
#   out($have, $status, $now, $last)   { have, active (a tile id; "station" when the station playing isn't the one [last]
#                                  started here, which its status doesn't name), note (or null), tiles }

use strict;

our @STATIONS = ([pirate_60s => '60s Pirate Radio', "1964\x{2013}1967"], [radio_70s => '70s Radio', 'The 1970s'], [fm_80s => '80s FM Stereo', 'The 1980s'],
	[radio_90s => '90s Radio', 'The 1990s'], [radio_00s => '2000s Radio', 'The 2000s']);
my %STATION = map { ($_->[0] => 1) } @STATIONS;
my @MONTHS = qw(January February March April May June July August September October November December);
# Its status's mode → the tile it is.
my %MODE = (on_this_day => 'otd', drift => 'drift', chart => 'chart', station => 'station');

sub tiles {
	my $now = shift;
	my @t = localtime(defined $now ? $now : time());
	return [
		{ id => 'otd', title => 'On This Day', subtitle => "Released on $t[3] $MONTHS[$t[4]]" },
		{ id => 'drift', title => 'Time-Travel Drift', subtitle => 'Slowly through the years' },
		(map { +{ id => $_->[0], title => $_->[1], subtitle => $_->[2] } } @STATIONS),
		{ id => 'chart', title => 'A Random Chart', subtitle => 'A day since the 60s' },
	];
}

sub words {
	my $id = shift;
	return undef unless defined $id && !ref $id;
	return ['otd_play'] if $id eq 'otd';
	return ['drift_play'] if $id eq 'drift';
	return ['random'] if $id eq 'chart';
	return ['stop'] if $id eq 'stop';
	return ['station', "station:$id"] if $STATION{$id};
	return undef;
}

sub out {
	my ($have, $status, $now, $last) = @_;
	$status = {} unless ref $status eq 'HASH';
	my $mode = defined $status->{mode} && !ref $status->{mode} ? $MODE{ $status->{mode} } : undef;
	$mode = $last if defined $mode && $mode eq 'station' && defined $last && !ref $last && $STATION{$last};
	my $ix = defined $status->{index_status} && !ref $status->{index_status} ? "$status->{index_status}" : '';
	my $note = !$have || $ix eq '' || $ix eq 'ok' ? undef
		: $ix eq 'running' ? 'Audio Time-Machine is still dating your library: some days may come up short.'
		: "Audio Time-Machine hasn\x{2019}t dated your library yet: start its Library Date Index in Lyrion.";
	return { have => ($have ? \1 : \0), active => ($have ? $mode : undef), note => $note, tiles => ($have ? tiles($now) : []) };
}

1;
