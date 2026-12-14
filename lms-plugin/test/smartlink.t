#!/usr/bin/perl
# Smart Picks as one with the Smart Picks plugin (item 304; SmartLink.pm, SmartBuild.pm, ApiSmartPicks.pm): while Lyrion
# runs that plugin (its `smartpicks` commands, set 1 or newer) Mallard builds nothing of its own and its picks, Why, Tune,
# "Not for me" and settings are the plugin's; the first time, Mallard's own list joins the plugin's, once; without the
# plugin, or one too old to say `smartpicks api`, everything is Mallard's own as before.
use strict;
use warnings;
use utf8;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

BEGIN {
	$INC{$_} = 1 for map { "Plugins/MallardHelper/$_.pm" } qw(ApiQobuz Ask Store Index ApiSettings ApiListenLater ApiApps);
	$INC{'Slim/Player/Client.pm'} = 1;
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}

# ---- Lyrion, and the Smart Picks plugin, stood in ------------------------------------------------------------------
our ($enabled, $api, @asked, %prefs, %store, @saved) = (0, 1);
my %plugin = (picks => { picks => { '2026-12-14' => [ { kind => 'adjacent', rank => 0, canon => 'duster', artist => 'Duster', album => 'Stratosphere' } ] }, seen => {}, blocks => {}, attempts => {} },
	tune => { window => 2, adventure => 2, genres => {}, decades => {}, more => [], never => [] }, settings => { enabled => 1, hour => 4, addTo => 'off' }, why => { at => 5 });
package Req { sub isStatusError { $_[0]{bad} } sub getResults { $_[0]{r} } }
package Prefs { sub get { $main::prefs{ $_[1] } } sub set { $main::prefs{ $_[1] } = $_[2] } }
package main;
{ no warnings qw(once redefine);
	*Slim::Utils::PluginManager::isEnabled = sub { $_[1] eq 'Plugins::SmartPicks::Plugin' ? $enabled : 0 };
	*Slim::Utils::Prefs::preferences = sub { bless {}, 'Prefs' };
	*Slim::Control::Request::executeRequest = sub {
		my $w = $_[1];
		push @asked, join ' ', @$w;
		return bless { bad => 1 }, 'Req' unless $enabled && $w->[0] eq 'smartpicks';
		my %p = map { /^(\w+):(.*)$/s ? ($1 => $2) : () } @$w[2 .. $#$w];
		my $v = $w->[1];
		my $r = $v eq 'api' ? (defined $api ? { api => $api, version => '0.0.4' } : undef)
			: $v eq 'picks' ? { day => '2026-12-14', doc => $plugin{picks} }
			: $v eq 'why' ? { why => $plugin{why} }
			: $v eq 'kick' ? { started => 1 }
			: $v eq 'rebuild' ? { ok => 1, building => ($p{tuned} ? 1 : 1) }
			: $v eq 'block' ? do { $plugin{picks}{blocks}{ lc $p{artist} } = { name => $p{artist} }; +{ removed => 1 } }
			: $v eq 'tune' ? do { $plugin{tune} = JSON::XS->new->decode($p{value}) if exists $p{value}; +{ tune => $plugin{tune}, (exists $p{value} ? (rebuilding => 1) : ()) } }
			: $v eq 'settings' ? do { $plugin{settings}{$_} = $p{$_} for keys %p; +{ %{ $plugin{settings} } } }
			: $v eq 'import' ? do { $plugin{imported} = JSON::XS->new->decode($p{value}); +{ blocks => 1, seen => 0, tune => 0 } }
			: undef;
		return bless { bad => !$r, r => $r }, 'Req';
	};
	*Slim::Utils::Timers::setTimer = sub {};
	*Plugins::MallardHelper::Apps::DEFAULT_COUNT = sub () { 200 };
	*Plugins::MallardHelper::Store::doc = sub { my $s = $store{ $_[0] }; $s ? ($s, 1) : (undef, 0) };
	*Plugins::MallardHelper::Store::put = sub { $store{ $_[0] } = $_[1]; 2 };
	*Plugins::MallardHelper::Store::mirrored = sub { 0 };
	*Plugins::MallardHelper::ApiSettings::_save = sub { push @saved, $_[0]; 1 };
}
BEGIN { no warnings "once"; *Plugins::MallardHelper::Apps::DEFAULT_COUNT = sub () { 200 } }
require JSON::XS;
require Plugins::MallardHelper::SmartBuild;
require Plugins::MallardHelper::ApiSmartPicks;
my $L = 'Plugins::MallardHelper::SmartLink';
my $B = 'Plugins::MallardHelper::SmartBuild';
my $A = 'Plugins::MallardHelper::ApiSmartPicks';
sub fresh { $L->can('_forget')->(); @asked = () }

%store = ('smart-picks' => { picks => {}, seen => { low => 9 }, blocks => { 'the cure' => { name => 'The Cure', ts => 1 } }, attempts => {} },
	settings => { smartPicks => \1, smartPicksHour => 6, smartPicksAddTo => 'library', smartPicksTune => { window => 3 } });

# ---- without the plugin: Mallard's own --------------------------------------------------------------------------------
fresh();
ok('no plugin: not linked, and its commands never asked', !$L->can('on')->() && !grep { /^smartpicks/ } @asked);
ok('Mallard\'s own settings', $B->can('hour')->() == 6 && $B->can('addTo')->() eq 'library' && $B->can('enabled')->());
ok('Mallard\'s own picks store', exists(($B->can('picksDoc')->())[0]{blocks}{'the cure'}));

$enabled = 1; $api = undef; fresh();
ok('a plugin too old to say `smartpicks api`: still Mallard\'s own', !$L->can('on')->() && $B->can('hour')->() == 6);

# ---- with it: one set of picks -----------------------------------------------------------------------------------------
$api = 1; fresh();
ok('the plugin there: linked', $L->can('on')->());
ok('the first time, Mallard\'s "Not for me", what it showed and its Tune go to the plugin', $plugin{imported}{blocks}{'the cure'} && $plugin{imported}{seen}{low} == 9 && $plugin{imported}{tune}{window} == 3);
ok('its hour and adding choice too, the plugin\'s being as installed', $plugin{settings}{hour} == 6 && $plugin{settings}{addTo} eq 'library');
ok('and remembered: only once', $prefs{smartPicksShared});
delete $plugin{imported}; fresh(); $L->can('on')->();
ok('linked again later: nothing taken twice', !$plugin{imported});

$plugin{settings} = { enabled => 0, hour => 9, addTo => 'later' };
ok("the settings are the plugin\x27s", !$B->can('enabled')->() && $B->can('hour')->() == 9 && $B->can('addTo')->() eq 'later');
ok('the Tune is the plugin\'s', $B->can('tune')->()->{window} == 2);
my ($all, $rev) = $B->can('picksDoc')->();
ok('the picks are the plugin\'s', $all->{picks}{'2026-12-14'}[0]{artist} eq 'Duster' && !exists $all->{blocks}{'the cure'});
ok('Mallard\'s own store is never written while linked', !defined $B->can('changePicks')->(sub { $_[0]{blocks}{x} = 1; 1 }) && !exists $store{'smart-picks'}{blocks}{x});
ok('today\'s build is the plugin\'s', $B->can('kick')->('2026-12-14', 0) == 1 && (grep { $_ eq 'smartpicks kick' } @asked));
ok('and a rebuild', ${ $B->can('rebuild')->(1)->{building} } && (grep { $_ eq 'smartpicks rebuild tuned:1' } @asked));

# ---- the routes ------------------------------------------------------------------------------------------------------
my @answer;
my $done = sub { @answer = @_ };
$A->can('_block')->({ artist => 'Slint' }, $done);
ok('"Not for me" goes to the plugin', $answer[0] == 200 && $answer[1]{removed} == 1 && $plugin{picks}{blocks}{slint});
$A->can('_setSettings')->({ hour => '7', add_to => 'off', enabled => \1 }, $done);
ok('the settings go to the plugin, not Mallard\'s document', $answer[0] == 200 && $plugin{settings}{hour} == 7 && $plugin{settings}{addTo} eq 'off' && $plugin{settings}{enabled} == 1 && !@saved);
ok('and are answered from it', $answer[1]{hour} == 7 && ${ $answer[1]{enabled} });
$A->can('_why')->({}, $done);
ok('Why these picks is the plugin\'s', $answer[1]{why}{at} == 5);

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
