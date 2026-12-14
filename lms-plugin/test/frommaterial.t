#!/usr/bin/perl
# The Mallard skin's window onto an installed Material (Skin/FromMaterial.pm, item 298): with NO Material every answer is
# the skin's own and nothing fails; with one (a stand-in shaped as Material 6.5's Plugins::MaterialSkin::Plugin) the home
# rows, CSS/JS, registered actions and the shared actions file other plugins gave it are the skin's
# too — its own first, never replaced — and nothing of Material's is ever changed.
use strict;
use warnings;
use utf8;
use FindBin;
use File::Temp qw(tempdir);
use JSON::XS;
binmode STDOUT, ':utf8';

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

my $PREFS = tempdir(CLEANUP => 1);
my @executed;
BEGIN {
	$INC{$_} = 1 for qw(Slim/Utils/Log.pm Slim/Utils/Prefs.pm Slim/Control/Request.pm);
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
package Slim::Utils::Log; sub logger { bless {}, 'Slim::Utils::Log' } sub warn {} sub import { no strict 'refs'; *{caller() . '::logger'} = \&logger }
package Slim::Utils::Prefs; sub dir { $PREFS } sub import {}
package Slim::Control::Request;
sub executeRequest { push @executed, join ' ', @{ $_[1] }; Material::Request->new }
package Material::Request;
sub new { bless {}, shift } sub getResult { no warnings "once"; $_[1] eq "actions" ? $Plugins::MaterialSkin::Plugin::ACTIONS : undef }
package main;
require Plugins::MallardHelper::Skin::FromMaterial;
my $FM = 'Plugins::MallardHelper::Skin::FromMaterial';
my $json = JSON::XS->new->canonical;

# ---- no Material ----
ok('no Material: not present', !$FM->can('present')->());
ok('no Material: a home row it has not is none', !defined Plugins::MallardHelper::Skin::FromMaterial::homeExtra('LL'));
ok('no Material: the skin\'s own row ids', join(',', Plugins::MallardHelper::Skin::FromMaterial::homeExtraIds('a', 'b')) eq 'a,b');
ok('no Material: the skin\'s own row list, as it was', Plugins::MallardHelper::Skin::FromMaterial::homeItems('[{"id":"x"}]') eq '[{"id":"x"}]');
my $own = [ 'plugins/Own/a.css' ];
ok('no Material: the skin\'s own CSS list, the same list', Plugins::MallardHelper::Skin::FromMaterial::files($own, 'getPluginCSS') == $own);
my $ownActions = { 'album' => [ { title => 'Mine' } ] };
ok('no Material: the skin\'s own actions, no command sent', Plugins::MallardHelper::Skin::FromMaterial::actions($ownActions) == $ownActions && !@executed);
mkdir "$PREFS/material-skin";
open(my $fh, '>', "$PREFS/material-skin/actions.json") or die; print $fh '{"album":[{"title":"Theirs"}]}'; close $fh;
ok('no Material: its actions file is not read (the skin serves its own)', !defined Plugins::MallardHelper::Skin::FromMaterial::actionsFile("$PREFS/mallard-skin/actions.json"));

# ---- a Material, with other plugins' registrations ----
my $handler = sub { $_[1]->([ { id => 'll1' } ]) };
# defined only now (a block would be compiled before the no-Material half runs)
our $HANDLER = $handler;
eval q{
	package Plugins::MaterialSkin::Plugin;
	our $ACTIONS = '{"album":[{"title":"Add to Listen Later","locked":1}],"tidal-album":[]}';
	my %extras = ('3rdparty_ListenLater' => { id => 'ListenLater', title => 'Listen Later', handler => $main::HANDLER },
		'3rdparty_LBF' => { id => 'LBF', title => 'For You', handler => sub {} });
	sub getPluginVersion { '6.5.2' }
	sub getHomeExtra { $extras{'3rdparty_' . $_[0]} }
	sub getHomExtrasIDs { map { (my $k = $_) =~ s/^3rdparty_//; $k } sort keys %extras }
	sub getHomeExtra3rdPartyItems { JSON::XS->new->canonical->encode([ map { { id => $_, title => $extras{$_}{title} } } sort keys %extras ]) }
	sub getPluginCSS { [ 'plugins/Own/a.css', 'plugins/LBF/material.css', 'http://elsewhere/x.css' ] }
	sub getPluginJS { [ 'plugins/LBF/material.js' ] }
	sub registerCustomAction { die 'the skin never registers with Material' }
1;
} or die $@;
ok('a Material: present', Plugins::MallardHelper::Skin::FromMaterial::present());
my $ll = Plugins::MallardHelper::Skin::FromMaterial::homeExtra('ListenLater');
ok('a Material: its Listen Later row, with the plugin\'s own handler', $ll && $ll->{handler} == $handler);
ok('a Material: a row it hasn\'t is none', !defined Plugins::MallardHelper::Skin::FromMaterial::homeExtra('Nope'));
ok('a Material: row ids, the skin\'s first, each once', join(',', Plugins::MallardHelper::Skin::FromMaterial::homeExtraIds('LBF', 'Own')) eq 'LBF,Own,ListenLater');
my $items = $json->decode(Plugins::MallardHelper::Skin::FromMaterial::homeItems('[{"id":"3rdparty_LBF","title":"Mine"}]'));
ok('a Material: the row list gains its rows, the skin\'s own kept (' . $json->encode($items) . ')',
	@$items == 2 && $items->[0]{title} eq 'Mine' && $items->[1]{id} eq '3rdparty_ListenLater');
ok('a Material: a row list the skin hasn\'t is Material\'s', @{ $json->decode(Plugins::MallardHelper::Skin::FromMaterial::homeItems('[]')) } == 2);
my $css = Plugins::MallardHelper::Skin::FromMaterial::files([ 'plugins/Own/a.css' ], 'getPluginCSS');
ok('a Material: CSS gains its plugins\' files, each once, only plugins/… (' . join(',', @$css) . ')',
	join(',', @$css) eq 'plugins/Own/a.css,plugins/LBF/material.css');
ok('a Material: JS too', join(',', @{ Plugins::MallardHelper::Skin::FromMaterial::files([], 'getPluginJS') }) eq 'plugins/LBF/material.js');
my $acts = Plugins::MallardHelper::Skin::FromMaterial::actions({ 'album' => [ { title => 'Mine' } ] });
ok('a Material: registered actions asked of it read-only (' . join('|', @executed) . ')', "@executed" eq 'material-skin plugin-actions');
ok('a Material: the skin\'s action first, then the plugin\'s', join(',', map { $_->{title} } @{ $acts->{album} }) eq 'Mine,Add to Listen Later');
ok('a Material: a section a plugin declared empty stays, empty', ref $acts->{'tidal-album'} eq 'ARRAY' && !@{ $acts->{'tidal-album'} });

my $file = Plugins::MallardHelper::Skin::FromMaterial::actionsFile("$PREFS/mallard-skin/actions.json");
ok('a Material: its shared actions file is served (' . ($file // 'none') . ')', $file && $json->decode($file)->{album}[0]{title} eq 'Theirs');
mkdir "$PREFS/mallard-skin";
open($fh, '>', "$PREFS/mallard-skin/actions.json") or die; print $fh '{"album":[{"title":"Mine"}],"track":[{"title":"T"}]}'; close $fh;
$file = Plugins::MallardHelper::Skin::FromMaterial::actionsFile("$PREFS/mallard-skin/actions.json");
my $f = $json->decode($file);
ok('a Material: both files, the skin\'s first', join(',', map { $_->{title} } @{ $f->{album} }) eq 'Mine,Theirs' && $f->{track}[0]{title} eq 'T');
open($fh, '>', "$PREFS/material-skin/actions.json") or die; print $fh '{"album":['; close $fh;
ok('a Material: its file unreadable → the skin\'s own, as it always was', !defined Plugins::MallardHelper::Skin::FromMaterial::actionsFile("$PREFS/mallard-skin/actions.json"));
open($fh, '<', "$PREFS/material-skin/actions.json") or die; my $kept = do { local $/; <$fh> }; close $fh;
ok('…and left exactly as it was', $kept eq '{"album":[');

ok('Material\'s messages are left to Lyrion (its push channel already brings them to the skin\'s page)', !Plugins::MallardHelper::Skin::FromMaterial->can('init'));

print "\n$pass/" . ($pass + $fail) . " Mallard skin / Material tests passed.\n";
exit($fail ? 1 : 0);
