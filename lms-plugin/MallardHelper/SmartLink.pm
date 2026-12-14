package Plugins::MallardHelper::SmartLink;

# SMART PICKS AS ONE WITH THE SMART PICKS PLUGIN (owner, 14 Dec, bug-list item 304: "if a user installs my smart picks
# plugin … they should work together as one"). While Lyrion runs the owner's Smart Picks plugin (meltface-80/Smart-Picks,
# its `smartpicks …` commands, set 1 or newer), Mallard keeps no Smart Picks of its own: the cards, Why these picks, the
# Tune, "Not for me" and the settings are that plugin's, asked through its commands, so Material's Home list, its app in
# My Apps and Mallard show ONE set of picks. Mallard's own build stands still (SmartBuild kick and the clock). Playing,
# adding and Listen Later stay Mallard's (the same picks, found on their service as before). Without the plugin, or with
# one too old to answer `smartpicks api`, everything is Mallard's own as it was.
#   THE FIRST TIME the plugin is found, Mallard's own "Not for me" list and the artists it showed lately join the plugin's,
#   with Mallard's Tune where the plugin keeps none and its hour and adding choice where the plugin's are still as
#   installed — once (the plugin's prefs remember it); nothing of the plugin's is overwritten.
#   on()                          1 while the plugin answers (looked at once a minute)
#   picks() why() tune() settings() block($artist) setTune($t) setSettings(%p) kick() rebuild($tuned)
#                                 the plugin's answers in Mallard's shapes; undef when it doesn't answer

use strict;
use JSON::XS ();
use Plugins::MallardHelper::SmartSources;
use Plugins::MallardHelper::Store;

use constant API => 1;     # the commands this Mallard speaks
use constant LOOK => 60;   # whether the plugin is there, asked again this often
my $json = JSON::XS->new->canonical;   # sent as a command's value: text (Lyrion's commands take characters)
my ($at, $on) = (0, 0);

sub _prefs { Slim::Utils::Prefs::preferences('plugin.mallardhelper') }

# One of the plugin's commands, answered at once (they never wait): its results, or undef.
sub ask {
	my ($verb, @args) = @_;
	my $r = eval { Slim::Control::Request::executeRequest(undef, ['smartpicks', $verb, @args]) };
	return undef unless $r && !$r->isStatusError;
	my $res = $r->getResults;
	return ref $res eq 'HASH' ? $res : {};
}

sub on {
	return $on if time() - $at < LOOK;
	$at = time();
	$on = 0;
	return 0 unless eval { Slim::Utils::PluginManager->isEnabled('Plugins::SmartPicks::Plugin') };
	my $r = ask('api') or return 0;
	$on = defined $r->{api} && !ref $r->{api} && $r->{api} =~ /^[0-9]+$/ && $r->{api} >= API ? 1 : 0;
	_take() if $on && !_prefs()->get('smartPicksShared');
	return $on;
}

sub _b { $_[0] ? \1 : \0 }

sub picks { my $r = ask('picks') or return undef; ref $r->{doc} eq 'HASH' ? $r->{doc} : undef }
sub why { my $r = ask('why') or return undef; $r->{why} }
sub tune { my $r = ask('tune') or return undef; ref $r->{tune} eq 'HASH' ? $r->{tune} : undef }
sub settings { ask('settings') }
sub kick { my $r = ask('kick') or return 0; $r->{started} ? 1 : 0 }
sub rebuild { my $r = ask('rebuild', ($_[0] ? 'tuned:1' : ())) or return { ok => \0, building => \0 }; { ok => \1, building => _b($r->{building}) } }
sub block { my $r = ask('block', 'artist:' . shift) or return undef; 0 + ($r->{removed} || 0) }
sub setTune { my $r = ask('tune', 'value:' . $json->encode(shift)) or return undef; { rebuilding => _b($r->{rebuilding}) } }
sub setSettings { my %p = @_; ask('settings', map { "$_:$p{$_}" } grep { defined $p{$_} } qw(enabled hour addTo)) }

# Mallard's own Smart Picks taken into the plugin, once.
sub _take {
	my ($all) = Plugins::MallardHelper::Store::doc('smart-picks');
	my ($s) = Plugins::MallardHelper::Store::doc('settings');
	$all = {} unless ref $all eq 'HASH';
	$s = {} unless ref $s eq 'HASH';
	my $value = { blocks => (ref $all->{blocks} eq 'HASH' ? $all->{blocks} : {}), seen => (ref $all->{seen} eq 'HASH' ? $all->{seen} : {}),
		(ref $s->{smartPicksTune} eq 'HASH' ? (tune => $s->{smartPicksTune}) : ()) };
	my $r = ask('import', 'value:' . $json->encode($value)) or return;
	my $now = settings() || {};
	my %p;
	my $h = $s->{smartPicksHour};
	$p{hour} = 0 + $1 if defined $h && !ref $h && "$h" =~ /^\s*([0-9]{1,2})\s*$/ && $1 <= 23 && ($now->{hour} // 4) == 4;
	my $add = Plugins::MallardHelper::SmartSources::addToOf($s);
	$p{addTo} = $add if $add ne 'off' && ($now->{addTo} // 'off') eq 'off';
	setSettings(%p) if %p;
	_prefs()->set(smartPicksShared => 1);
}

# For tests: looked at afresh.
sub _forget { ($at, $on) = (0, 0) }

1;
