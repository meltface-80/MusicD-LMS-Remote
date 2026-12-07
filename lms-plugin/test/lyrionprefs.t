#!/usr/bin/perl
# Lyrion's own settings drawn by the apps (item 276e; LyrionPrefs.pm): Lyrion's words, Lyrion's choices, a player's
# setting only for a player that has it, and nothing written that Lyrion wouldn't offer.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

# stand-ins for Lyrion: prefs, strings, players
my %server = (groupdiscs => 1, autorescan => 0, browseagelimit => 100, ignoredarticles => 'The A', playtrackalbum => 1, variousArtistAutoIdentification => 1, defeatDestructiveTouchToPlay => 4);
my %players;
{ package Pref; sub new { my ($c, $h) = @_; bless { h => $h }, $c } sub get { $_[0]{h}{$_[1]} } sub set { $_[0]{h}{$_[1]} = $_[2] }
  sub client { my ($s, $c) = @_; Pref->new($players{ $c->id }{prefs}) } }
{ package Slim::Utils::Prefs; sub preferences { Pref->new(\%server) } }
{ package Slim::Utils::Strings; my %S = (SETUP_TRANSITIONTYPE => 'Crossfade', TRANSITION_NONE => 'No Crossfade', TRANSITION_CROSSFADE => 'Crossfade', SETUP_GROUPDISCS_DESC => 'Group <b>discs</b>  as one.');
  sub stringExists { exists $S{$_[0]} } sub string { $S{$_[0]} } }
{ package Player; sub new { my ($c, %a) = @_; bless {%a}, $c } sub id { $_[0]{id} } sub name { $_[0]{name} } sub maxTransitionDuration { $_[0]{max} } sub canDoReplayGain { $_[0]{rg} } }
{ package Slim::Player::Client; sub getClient { my $p = $players{ $_[0] // '' }; $p ? $p->{c} : undef } }
$players{'aa:01'} = { c => Player->new(id => 'aa:01', name => 'Kitchen', max => 10, rg => 1), prefs => { transitionType => 1, transitionDuration => 7, replayGainMode => 2 } };
$players{'aa:02'} = { c => Player->new(id => 'aa:02', name => 'Radio', max => 0, rg => 0), prefs => {} };
require Plugins::MallardHelper::LyrionPrefs;
my $P = 'Plugins::MallardHelper::LyrionPrefs';

my $a = $P->can('answer')->('aa:01');
my %sec = map { ($_->{id} => $_) } @{ $a->{sections} };
my %item = map { ($_->{key} => $_) } map { @{ $_->{items} } } @{ $a->{sections} };
ok('the player named', $a->{player}{name} eq 'Kitchen' && $sec{player}{title} eq 'Kitchen');
ok('Lyrion\'s own words', $item{transitionType}{label} eq 'Crossfade' && $item{transitionType}{choices}[0]{label} eq 'No Crossfade');
ok('a word Lyrion lacks: its token, never empty', $item{transitionSmart}{label} eq 'SETUP_TRANSITIONSMART');
ok('a note without Lyrion\'s HTML', $item{groupdiscs}{note} eq 'Group discs as one.');
ok('the player\'s own value, as text', $item{transitionDuration}{value} eq '7' && $item{replayGainMode}{value} eq '2');
ok('a player setting falls back to the server\'s', $item{playtrackalbum}{value} eq '1' && $item{defeatDestructiveTouchToPlay}{value} eq '4');
ok('numbers come as Lyrion\'s range of choices', @{ $item{transitionDuration}{choices} } == 11 && $item{transitionDuration}{choices}[10]{value} eq '10' && $item{transitionDuration}{choices}[3]{label} eq '3 s');
ok('dB from -20 to 20', $item{remoteReplayGain}{choices}[0]{value} eq '-20' && $item{remoteReplayGain}{choices}[-1]{value} eq '20');
ok('a library setting says it needs a rescan', ($item{variousArtistAutoIdentification}{after} // '') eq 'rescan' && !exists $item{autorescan}{after});
ok('a setting Lyrion rescans everything for says so', ($item{groupdiscs}{after} // '') eq 'wipe' && ($item{ignoredarticles}{after} // '') eq 'wipe');
ok('text is text', $item{ignoredarticles}{kind} eq 'text' && $item{ignoredarticles}{value} eq 'The A' && !@{ $item{ignoredarticles}{choices} });
ok('a value set elsewhere stays among the choices', do { $server{browseagelimit} = 333; my %i = map { ($_->{key} => $_) } map { @{ $_->{items} } } @{ $P->can('answer')->(undef)->{sections} }; grep { $_->{value} eq '333' } @{ $i{browseagelimit}{choices} } });

my $b = $P->can('answer')->('aa:02');
my %bi = map { ($_->{key} => $_) } map { @{ $_->{items} } } @{ $b->{sections} };
ok('a player without crossfade or ReplayGain: not offered', !$bi{transitionType} && !$bi{replayGainMode} && $bi{playtrackalbum});
my $none = $P->can('answer')->(undef);
ok('no player: the library alone', @{ $none->{sections} } == 1 && $none->{sections}[0]{id} eq 'library' && !$none->{player});

my $ch = $P->can('change');
my ($code, $out) = $ch->({ key => 'transitionDuration', player => 'aa:01', value => '4' }, 'Mallard');
ok('changed: written as a number, read back', $code == 200 && $players{'aa:01'}{prefs}{transitionDuration} == 4 && $out->{item}{value} eq '4');
($code) = $ch->({ key => 'transitionDuration', player => 'aa:01', value => '11' });
ok('beyond Lyrion\'s range: refused, nothing written', $code == 400 && $players{'aa:01'}{prefs}{transitionDuration} == 4);
($code) = $ch->({ key => 'transitionType', player => 'aa:02', value => '1' });
ok('a setting the player lacks: refused', $code == 400 && !exists $players{'aa:02'}{prefs}{transitionType});
($code) = $ch->({ key => 'transitionType', player => 'zz', value => '1' });
ok('no such player: 404', $code == 404);
($code) = $ch->({ key => 'mediadirs', value => '/' });
ok('a setting not in the table: 404, never written', $code == 404 && !exists $server{mediadirs});
($code, $out) = $ch->({ key => 'groupdiscs', value => '0' });
ok('a wipe without a yes: refused, nothing written', $code == 409 && $out->{confirm} && $server{groupdiscs} == 1);
($code, $out) = $ch->({ key => 'groupdiscs', value => '0', confirm => 1 });
ok('a server setting', $code == 200 && $server{groupdiscs} == 0 && $out->{item}{value} eq '0');
$server{dontTriggerScanOnPrefChange} = 1;
($code, $out) = $ch->({ key => 'groupdiscs', value => '1' });
ok('Lyrion told not to rescan on a change: its next scan, no yes needed', $code == 200 && $out->{item}{after} eq 'rescan');
delete $server{dontTriggerScanOnPrefChange};
($code) = $ch->({ key => 'ignoredarticles', value => "The\nA", confirm => 1 });
ok('text: one line only', $code == 400 && $server{ignoredarticles} eq 'The A');
($code) = $ch->({ key => 'ignoredarticles', value => '  The A Le  ', confirm => 1 });
ok('text: trimmed', $code == 200 && $server{ignoredarticles} eq 'The A Le');
($code) = $ch->({ key => 'playtrackalbum', player => 'aa:02', value => { x => 1 } });
ok('a value that is not a value: refused', $code == 400);

print "\n$pass/" . ($pass + $fail) . " Lyrion settings tests passed.\n";
exit($fail ? 1 : 0);
