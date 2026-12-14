#!/usr/bin/perl
# A plugin's page on Home (item 270; ApiHomeApps.pm, Settings.pm homeApps, ApiSettings.pm): a tab added by a long press,
# found again at every read (picture, title, place), its albums (a folder of albums inside a tab of folders), a batch of
# row tokens run in order, and switching the row off taking the tab away for good.
use strict;
use warnings;
use FindBin;
use JSON::PP ();

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

# ---- stand-ins: the store, the engine (a Qobuz-shaped plugin) -----------------------------------------------------
my ($doc, $rev, $mirrored) = ({}, 1, 0);
my (%acts, @ran, $listed);
{ package Plugins::MallardHelper::Store;
  sub doc { ($doc, $rev) } sub put { my ($n, $d, $r) = @_; return undef if $r != $rev; $doc = $d; ++$rev } sub mirrored { $mirrored } }
my $T = JSON::PP::true;
sub album { my ($t, $a) = @_; +{ kind => 'playable', title => $t, subtitle => $a, go => "go:$t", play => "play:$t", add => "add:$t", insert => "insert:$t", album_page => $T, image_key => "url-$t" } }
my %pages = (
	top => [ { kind => 'node', title => 'Mes favoris', go => 'fav', image_path => 'plugins/Qobuz/html/images/favorites.png', glyph => $T },
		{ kind => 'node', title => 'Nouveautés', go => 'new', image_path => 'plugins/Qobuz/html/images/new.png', glyph => $T },
		{ kind => 'node', title => 'Meilleures ventes', go => 'best', image_path => 'plugins/Qobuz/html/images/bestsellers.png', glyph => $T },
		{ kind => 'search', title => 'Recherche', search => 's' } ],
	new => [ map { album("New $_", "Artist $_") } 1 .. 50 ],
	best => [ { kind => 'text', title => 'Top of the week', line => $T }, map { album("Best $_", "B $_") } 1 .. 5 ],
	fav => [ { kind => 'node', title => 'Titres', go => 'favtracks', image_path => 'tracks.png' }, { kind => 'node', title => 'Artistes', go => 'favartists', image_path => 'artists.png' },
		{ kind => 'node', title => 'Albums', go => 'favalbums', image_path => 'albums.png' } ],
	favalbums => [ map { album("Fav $_", "F $_") } 1 .. 30 ],
	favtracks => [ map { +{ kind => 'playable', title => "Track $_", play => "p$_" } } 1 .. 5 ],
	favartists => [ map { +{ kind => 'node', title => "Artist $_", go => "a$_" } } 1 .. 5 ],
);
{ package Plugins::MallardHelper::ApiApps;
  sub player { $_[0] // 'p1' }
  sub list { $listed++; $_[2]->({ apps => [ { tag => 'qobuz', go => { page => 'top' } } ] }) }
  sub _lookup { my $t = $_[0]; return undef if ($t // '') eq 'expired'; $acts{$t} || { page => $t } }
  sub run { my ($act, $pid, $start, $count, $cb) = @_; push @ran, $act->{page};
    return $cb->(undef, 503) if $act->{page} eq 'broken';
    my $rows = $pages{ $act->{page} };
    return $cb->({ menu => { rows => [] } }) unless $rows;   # a play/add/insert: done
    $cb->({ menu => { rows => [ @$rows[0 .. ($count - 1 < $#$rows ? $count - 1 : $#$rows)] ] } }) } }
{ package Plugins::MallardHelper::Apps; use constant DEFAULT_COUNT => 100 }
BEGIN {
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
	$INC{$_} = 1 for qw(Plugins/MallardHelper/Store.pm Plugins/MallardHelper/OnlineRescan.pm Plugins/MallardHelper/FileTags.pm Plugins/MallardHelper/ApiApps.pm Plugins/MallardHelper/Apps.pm);
	eval { require Digest::SHA1; 1 } or do { require Digest::SHA; $INC{'Digest/SHA1.pm'} = 1; no strict 'refs'; *{'Digest::SHA1::sha1_hex'} = \&Digest::SHA::sha1_hex };
}
require Plugins::MallardHelper::ApiSettings;
require Plugins::MallardHelper::ApiHomeApps;
my $H = 'Plugins::MallardHelper::ApiHomeApps';
my %GET = Plugins::MallardHelper::ApiSettings::routes();
my %POST = (Plugins::MallardHelper::ApiSettings::posts(), $H->can('posts')->());
my %HGET = $H->can('routes')->();
sub call { my ($h, $q) = @_; my @r; $h->($q, sub { @r = @_ }); @r }
sub ids { [ map { $_->{id} } @{ $_[0] } ] }

# ---- finding the tab again ------------------------------------------------------------------------------------------
my $find = $H->can('find');
my $top = $pages{top};
ok('by its picture and title', ($find->({ title => 'Nouveautés', image_path => 'plugins/Qobuz/html/images/new.png', index => 9 }, $top) || {})->{go} eq 'new');
ok('by its picture alone when Lyrion now names it in another language', ($find->({ title => 'New Releases', image_path => 'plugins/Qobuz/html/images/new.png', index => 9 }, $top) || {})->{go} eq 'new');
ok('…not by a picture two rows wear: then its title', ($find->({ title => 'Meilleures ventes', image_path => 'shared.png' }, [ map { +{ %$_, image_path => 'shared.png' } } @$top ]) || {})->{go} eq 'best');
ok('by its title when it has no picture', ($find->({ title => 'Meilleures ventes' }, $top) || {})->{go} eq 'best');
ok('by its place when nothing else names it', ($find->({ title => 'Gone', index => 1 }, $top) || {})->{go} eq 'new');
ok('…never a row that opens nothing (the search row)', !defined $find->({ title => 'Gone', index => 3 }, $top));
ok('the folder named "album" judged first, three at most besides', join(',', map { $_->{go} } @{ $H->can('folders')->($pages{fav}) }) eq 'favalbums,favtracks,favartists');

# ---- adding ----------------------------------------------------------------------------------------------------------
my @r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Nouveautés', image_path => 'plugins/Qobuz/html/images/new.png', index => 1 });
ok('added: 200, its id, at the TOP of the layout, on', $r[0] == 200 && $r[1]{id} =~ /^app:qobuz:[0-9a-f]{10}$/ && $r[1]{rows}[0]{id} eq $r[1]{id} && $r[1]{rows}[0]{on});
my $newId = $r[1]{id};
ok('…named for the apps (settings/home-rows answers it too)', $r[1]{apps}[0]{title} eq 'Nouveautés' && (call($GET{'settings/home-rows'}, {}))[1]{apps}[0]{id} eq $newId);
ok('…kept in the settings', $doc->{homeApps}[0]{tag} eq 'qobuz' && $doc->{homeApps}[0]{image_path} =~ /new\.png$/);
@r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Nouveautés', image_path => 'plugins/Qobuz/html/images/new.png', index => 1 });
ok('added twice: one row', !${ $r[1]{added} } && (grep { $_->{id} eq $newId } @{ $r[1]{rows} }) == 1 && @{ $doc->{homeApps} } == 1);
@r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Mes favoris', image_path => 'plugins/Qobuz/html/images/favorites.png', index => 0 });
my $favId = $r[1]{id};
ok('a second tab: above the first', $r[1]{rows}[0]{id} eq $favId && $r[1]{rows}[1]{id} eq $newId);
ok('not a page: 400', (call($POST{'home/apps/add'}, { tag => 'bad tag', title => 'X' }))[0] == 400 && (call($POST{'home/apps/add'}, { tag => 'qobuz', title => '  ' }))[0] == 400);
$mirrored = 1;
ok('while a server mirrors the store: 409', (call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Meilleures ventes' }))[0] == 409);
$mirrored = 0;

# ---- its albums --------------------------------------------------------------------------------------------------------
@r = call($HGET{'home/app'}, { id => $newId });
ok('a tab of albums: 40 for the carousel, its page token, the title as added', $r[0] == 200 && @{ $r[1]{rows} } == 40 && $r[1]{page} eq 'new' && $r[1]{title} eq 'Nouveautés' && $r[1]{rows}[0]{play} eq 'play:New 1');
@r = call($HGET{'home/app'}, { id => $newId, count => 500 });
ok('the grid: all 50 (200 at most)', @{ $r[1]{rows} } == 50);
@ran = ();
@r = call($HGET{'home/app'}, { id => $newId });
ok('kept two minutes: Lyrion not asked again', !@ran && @{ $r[1]{rows} } == 40);
@r = call($HGET{'home/app'}, { id => $favId });
ok('a tab of folders (My Favorites): its Albums folder found by its rows', $r[0] == 200 && $r[1]{page} eq 'favalbums' && @{ $r[1]{rows} } == 30 && $r[1]{rows}[0]{title} eq 'Fav 1');
@r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Meilleures ventes', image_path => 'plugins/Qobuz/html/images/bestsellers.png', index => 2 });
my $bestId = $r[1]{id};
@r = call($HGET{'home/app'}, { id => $bestId });
ok('a line above the albums is left out', @{ $r[1]{rows} } == 5 && !grep { $_->{line} } @{ $r[1]{rows} });
ok('a row no longer on Home: 404', (call($HGET{'home/app'}, { id => 'app:qobuz:ffffffffff' }))[0] == 404);
{ local $pages{top} = [ grep { ($_->{go} // '') ne 'best' } @{ $pages{top} } ]; $H->can('_forget')->();
  @r = call($HGET{'home/app'}, { id => $bestId });
  ok('the tab gone from the plugin: an answer with nothing, never someone else\'s page', $r[0] == 200 && !@{ $r[1]{rows} } && $r[1]{missing}); }
{ no warnings 'redefine'; local *Plugins::MallardHelper::ApiApps::list = sub { $_[2]->({ apps => [] }) }; $H->can('_forget')->();
  @r = call($HGET{'home/app'}, { id => $newId });
  ok('the plugin not in Lyrion: installed false, nothing', $r[0] == 200 && !${ $r[1]{installed} } && !@{ $r[1]{rows} }); }
{ local $pages{top} = undef; local $acts{'top'}; no warnings 'redefine'; local *Plugins::MallardHelper::ApiApps::list = sub { $_[2]->({ apps => [ { tag => 'qobuz', go => { page => 'broken' } } ] }) }; $H->can('_forget')->();
  ok('no answer: 503 unavailable', (call($HGET{'home/app'}, { id => $newId }))[0] == 503); }
$H->can('_forget')->();

# ---- a batch -------------------------------------------------------------------------------------------------------------
@ran = ();
@r = call($POST{'apps/act-all'}, { tokens => [ 'play:New 1', 'add:New 2', 'add:New 3' ], zone_or_output_id => 'p2' });
ok('tokens run in order: played, then added', $r[0] == 200 && $r[1]{done} == 3 && join(',', @ran) eq 'play:New 1,add:New 2,add:New 3');
@r = call($POST{'apps/act-all'}, { tokens => [ 'expired', 'add:New 2' ] });
ok('an expired one counted as failed, the rest run', $r[1]{done} == 1 && $r[1]{failed} == 1);
ok('all expired: 410', (call($POST{'apps/act-all'}, { tokens => [ 'expired' ] }))[0] == 410);
ok('none: 400', (call($POST{'apps/act-all'}, { tokens => [] }))[0] == 400);

# ---- switched off: gone for good -----------------------------------------------------------------------------------------
my $rows = (call($GET{'settings/home-rows'}, {}))[1]{rows};
@r = call($POST{'settings/home-rows'}, { rows => [ map { +{ id => $_->{id}, on => ($_->{id} eq $newId ? JSON::PP::false : JSON::PP::true) } } @$rows ] });
ok('switched off: the row and the tab taken away', $r[0] == 200 && !grep({ $_->{id} eq $newId } @{ $r[1]{rows} }) && !grep({ $_->{id} eq $newId } @{ $doc->{homeApps} }) && !grep({ $_->{id} eq $newId } @{ $r[1]{apps} }));
ok('…the others kept where they were', (grep { $_->{id} eq $favId } @{ $r[1]{rows} }) == 1 && @{ $doc->{homeApps} } == 2);
my $first = $r[1]{rows}[0]{id};
@r = call($POST{'settings/home-rows'}, { rows => [ map { +{ id => $_->{id}, on => JSON::PP::true } } reverse @{ $r[1]{rows} } ] });
ok('moved: kept in its new place', $first =~ /^app:/ && $r[1]{rows}[-1]{id} eq $first);
@r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Nouveautés', image_path => 'plugins/Qobuz/html/images/new.png', index => 1 });
ok('added again by a long press: back, at the top', ${ $r[1]{added} } && $r[1]{rows}[0]{id} eq $newId);

# ---- item 271: tabs that wear one picture, and an off row in the answers ------------------------------------------------
@r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'My Purchases', image_path => 'plugins/Qobuz/html/images/new.png', index => 4 });
ok('a tab wearing another tab\'s picture is a page of its own (Qobuz\'s tabs share one icon)', ${ $r[1]{added} } && $r[1]{id} ne $newId && $r[1]{rows}[0]{id} eq $r[1]{id});
my $buyId = $r[1]{id};
ok('…and its own albums are found by its title among the tabs sharing the picture', ($find->({ title => 'Meilleures ventes', image_path => 'shared.png' }, [ map { +{ %$_, image_path => 'shared.png' } } @$top ]) || {})->{go} eq 'best');
$rows = $r[1]{rows};
@r = call($POST{'settings/home-rows'}, { rows => [ map { +{ id => $_->{id}, on => ($_->{id} eq 'lbnew' ? JSON::PP::false : JSON::PP::true) } } @$rows ] });
ok('a row switched off while a page is on Home: the answer says off', $r[0] == 200 && !${ (grep { $_->{id} eq 'lbnew' } @{ $r[1]{rows} })[0]{on} } && (grep { $_->{id} eq $buyId } @{ $r[1]{rows} }) == 1);
ok('…and so does the layout read again', !${ (grep { $_->{id} eq 'lbnew' } @{ (call($GET{'settings/home-rows'}, {}))[1]{rows} })[0]{on} });
@r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'In the Press', image_path => 'plugins/Qobuz/html/images/new.png', index => 5 });
ok('a page added: the row switched off stays off in the answer', ${ $r[1]{added} } && !${ (grep { $_->{id} eq 'lbnew' } @{ $r[1]{rows} })[0]{on} });
{ require Digest::MD5; my $oldId = 'app:qobuz:' . substr(Digest::MD5::md5_hex('pic:old.png'), 0, 10);
  push @{ $doc->{homeApps} }, { id => $oldId, tag => 'qobuz', title => 'Old Tab', image_path => 'old.png', index => 6 };
  @r = call($POST{'home/apps/add'}, { tag => 'qobuz', title => 'Old Tab', image_path => 'old.png', index => 6 });
  ok('a tab added under an older id: already there, that id kept', !${ $r[1]{added} } && $r[1]{id} eq $oldId && (grep { $_->{title} eq 'Old Tab' } @{ $doc->{homeApps} }) == 1); }

# ---- item 274: a plugin's own rows while Lyrion lacks the plugin --------------------------------------------------------
ok('Lyrion can\'t say which plugins it runs: nothing left out', !@{ (call($GET{'settings/home-rows'}, {}))[1]{absent} });
my %tags = (qobuz => 1, audiotimemachine => 1);   # Lyrion's dispatch table, by the `can <tag> items ?` it answers
{ package FakeCan; sub isStatusError { 0 } sub getResult { $_[0]{can} } }
{ no warnings 'once'; *Slim::Control::Request::executeRequest = sub { my (undef, $cmd) = @_; bless { can => ($tags{ $cmd->[1] } ? 1 : 0) }, 'FakeCan' }; }
@r = call($GET{'settings/home-rows'}, {});
ok('ListenBrainz Fresh Releases removed: its two rows named absent', join(',', @{ $r[1]{absent} }) eq 'lbforyou,lbnew');
ok('…and kept in the layout, in their state (back with the plugin as they were)', (grep { $_->{id} eq 'lbnew' && !${ $_->{on} } } @{ $r[1]{rows} }) == 1 && (grep { $_->{id} eq 'lbforyou' } @{ $r[1]{rows} }) == 1);
@r = call($POST{'settings/home-rows'}, { rows => [ map { +{ id => $_->{id}, on => ($_->{on} ? JSON::PP::true : JSON::PP::false) } } grep { $_->{id} ne 'lbforyou' && $_->{id} ne 'lbnew' } @{ $r[1]{rows} } ] });
ok('a save that leaves them out (the list didn\'t show them) keeps them, and says absent again', $r[0] == 200 && join(',', @{ $r[1]{absent} }) eq 'lbforyou,lbnew' && (grep { $_->{id} eq 'lbnew' } @{ $r[1]{rows} }) == 1);
$tags{listenbrainzfreshreleases} = 1;
ok('the plugin back: nothing left out', !@{ (call($GET{'settings/home-rows'}, {}))[1]{absent} });
$tags{audiotimemachine} = 0;
ok('Audio Time-Machine removed: its row named absent (item 311)', join(',', @{ (call($GET{'settings/home-rows'}, {}))[1]{absent} }) eq 'timemachine');
$tags{audiotimemachine} = 1;
ok('Settings absentRows: Lyrion can\'t say hides nothing', !@{ Plugins::MallardHelper::Settings::absentRows(undef) } && !@{ Plugins::MallardHelper::Settings::absentRows(sub { undef }) });

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
