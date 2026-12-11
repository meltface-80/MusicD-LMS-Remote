#!/usr/bin/perl
# Streaming albums' genres (lms-plugin/MallardHelper/StreamGenres.pm, item 283) against stand-ins for the store, Qobuz's
# plugin and Music & Artist Information: the service's name is no genre once another is known; the genres Lyrion gave are
# kept when its next online import takes them away; MAI is asked only for an album with none; a Qobuz album counts under
# every genre above its own in Qobuz's tree; and nothing is asked or kept while a server mirrors the store.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

our (%docs, $mirrored, %enabled, @maiAsked, %maiAnswer, %discogs, @treeAsked, %tree, $treeBroken);
BEGIN {
	$INC{'Plugins/MallardHelper/Store.pm'} = 1;
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
package Plugins::MallardHelper::Store;
sub doc { my $d = $main::docs{ $_[0] }; return $d ? ($d->[0], $d->[1]) : (undef, 0) }
sub view { doc(@_) }
sub put { my ($n, $v, $rev) = @_; my $cur = $main::docs{$n} ? $main::docs{$n}[1] : 0; return undef if ($rev // 0) != $cur; $main::docs{$n} = [ $v, $cur + 1 ]; $cur + 1 }
sub mirrored { $main::mirrored }
package Slim::Music::Import; sub stillScanning { 0 }
package Slim::Utils::PluginManager; sub isEnabled { $main::enabled{ $_[1] } }
# Lyrion's timers: a step's short wait runs at once; a time-out (20 s) never comes, as an answer always does here.
package Slim::Utils::Timers; sub setTimer { my (undef, $when, $cb) = @_; $cb->() if $when - Time::HiRes::time() < 10 }
package Plugins::Qobuz::Plugin; sub getAPIHandler { bless {}, 'QobuzApi' }
package QobuzApi;
sub getGenres { my ($self, $cb, $parent) = @_; my $p = $parent // ''; push @main::treeAsked, $p;
	return $cb->(undef) if $main::treeBroken && $p eq $main::treeBroken;
	$cb->({ genres => { items => [ map { +{ id => $_->[0], name => $_->[1] } } @{ $main::tree{$p} || [] } ] } }) }
package Plugins::MusicArtistInfo::API;
sub getAlbumGenres { my ($class, $cb, $args) = @_; push @main::maiAsked, $args; $cb->($main::maiAnswer{ $args->{album} } || {}) }
package Plugins::MusicArtistInfo::Discogs;
sub getAlbum { my ($class, $client, $cb, $args) = @_; $cb->($main::discogs{ $args->{album} }) }
package main;
require Plugins::MallardHelper::StreamGenres;
my $SG = 'Plugins::MallardHelper::StreamGenres';

sub tidal { my ($id, $title, @g) = @_; +{ id => $id, extid => "tidal:album:$id", title => $title, subtitle => 'Artist', genre => $g[0], genres => [@g] } }
sub genres { join ',', @{ $_[0]{genres} || [] } }

# ---- the pure stamp ---------------------------------------------------------------------------------------------------
my @r = (tidal(1, 'Only Tidal', 'TIDAL'), tidal(2, 'With MAI', 'TIDAL', 'Rock', 'Alternative'),
	{ id => 3, title => 'Local', genre => 'Jazz', genres => ['Jazz'] },
	{ id => 4, extid => 'qobuz:album:44', title => 'Q', genre => 'Vocal Jazz', genres => ['Vocal Jazz'] });
my $n = $SG->can('stamp')->(\@r, {});
ok('a TIDAL album with only "TIDAL" keeps it while nothing else is known', genres($r[0]) eq 'TIDAL' && $r[0]{genre} eq 'TIDAL');
ok('"TIDAL" dropped once Lyrion has real genres for it (' . genres($r[1]) . ')', genres($r[1]) eq 'Rock,Alternative' && $r[1]{genre} eq 'Rock');
ok('a local album is never touched', genres($r[2]) eq 'Jazz');
ok('a Qobuz album with no tree known is as Lyrion gave it', genres($r[3]) eq 'Vocal Jazz');
ok('one record changed', $n == 1);
ok('placeholders: the services\' names and "No Genre"', $SG->can('placeholder')->('Tidal') && $SG->can('placeholder')->(' QOBUZ ') && $SG->can('placeholder')->('No Genre') && !$SG->can('placeholder')->('Rock'));

# ---- kept across Lyrion's next online import ----------------------------------------------------------------------------
$mirrored = 1;
$SG->can('start')->(\@r);
ok('nothing kept while a server mirrors the store', !%docs);
$mirrored = 0;
$SG->can('start')->(\@r);
ok('Lyrion\'s real genres kept by album', join(',', @{ $docs{'stream-genres'}[0]{seen}{'tidal:album:2'} || [] }) eq 'Rock,Alternative'
	&& !exists $docs{'stream-genres'}[0]{seen}{'tidal:album:1'});
my @again = (tidal(2, 'With MAI', 'TIDAL'));   # Lyrion's online import put "TIDAL" back
$SG->can('stampFromStore')->(\@again);
ok('a later import that takes them away: the kept ones (' . genres($again[0]) . ')', genres($again[0]) eq 'Rock,Alternative');

# ---- Music & Artist Information --------------------------------------------------------------------------------------
%docs = ();
my @m = (tidal(10, 'Blue', 'TIDAL'), tidal(11, 'Nothing', 'TIDAL'), tidal(12, 'Disco', 'TIDAL'), tidal(13, 'Owned', 'TIDAL', 'Pop'),
	{ id => 14, extid => 'qobuz:album:14', title => 'Q2', genre => 'Bebop', genres => ['Bebop'] }, tidal(10, 'Blue', 'TIDAL'));
%maiAnswer = (Blue => { genres => ['Jazz', 'Cool Jazz', 'Bop'] });
%discogs = (Disco => { genre => ['Electronic'] });
$SG->can('start')->(\@m);
ok('MAI not asked while it isn\'t enabled', !@maiAsked);
%enabled = ('Plugins::MusicArtistInfo::Plugin' => 1);
$SG->can('start')->(\@m);
ok('MAI asked only for streaming albums with no genre, each once (' . join(',', map { $_->{album} } @maiAsked) . ')',
	join(',', map { $_->{album} } @maiAsked) eq 'Blue,Nothing,Disco');
ok('asked as MAI\'s importer asks: album, artist and extid', $maiAsked[0]{artist} eq 'Artist' && $maiAsked[0]{extid} eq 'tidal:album:10');
ok('stamped: MAI\'s first two, its Discogs where it has none, still "TIDAL" where neither',
	genres($m[0]) eq 'Jazz,Cool Jazz' && genres($m[5]) eq 'Jazz,Cool Jazz' && genres($m[2]) eq 'Electronic' && genres($m[1]) eq 'TIDAL');
my $mai = $docs{'stream-genres'}[0]{mai};
ok('kept: what was found, and none as [] with the time', join(',', @{ $mai->{'tidal:album:10'}{g} }) eq 'Jazz,Cool Jazz'
	&& ref $mai->{'tidal:album:11'}{g} eq 'ARRAY' && !@{ $mai->{'tidal:album:11'}{g} } && $mai->{'tidal:album:11'}{at} > 0);
@maiAsked = ();
my @m2 = map { tidal($_->{id}, $_->{title}, 'TIDAL') } @m[0 .. 2];
$SG->can('stampFromStore')->(\@m2);
$SG->can('start')->(\@m2);
ok('nothing asked again within the week, and the next build is stamped from what was kept', !@maiAsked && genres($m2[0]) eq 'Jazz,Cool Jazz');
$docs{'stream-genres'}[0]{mai}{'tidal:album:11'}{at} -= 8 * 86400;
$SG->can('start')->(\@m2);
ok('none asked again after a week (' . join(',', map { $_->{album} } @maiAsked) . ')', join(',', map { $_->{album} } @maiAsked) eq 'Nothing');

# ---- Qobuz's genre tree ------------------------------------------------------------------------------------------------
%docs = (); @maiAsked = ();
%tree = ('' => [[80, 'Jazz'], [112, 'Pop/Rock']], 80 => [[89, 'Vocal Jazz'], [90, 'Bebop']], 112 => [[116, 'Rock']], 116 => [[119, 'Hard Rock']]);
my @q = ({ id => 20, extid => 'qobuz:album:20', title => 'V', genre => 'Vocal Jazz', genres => ['Vocal Jazz'] },
	{ id => 21, extid => 'qobuz:album:21', title => 'H', genre => 'Hard Rock', genres => ['Hard Rock'] },
	{ id => 22, title => 'Local vocal', genre => 'Vocal Jazz', genres => ['Vocal Jazz'] });
$SG->can('start')->(\@q);
ok('no tree read while Qobuz\'s plugin isn\'t enabled', !@treeAsked);
$enabled{'Plugins::Qobuz::Plugin'} = 1;
$SG->can('start')->(\@q);
ok('the whole tree read, every list once (' . join(',', @treeAsked) . ')', join(',', sort @treeAsked) eq ',112,116,119,80,89,90');
ok('a Qobuz album under every genre above its own (' . genres($q[0]) . ' / ' . genres($q[1]) . ')',
	genres($q[0]) eq 'Vocal Jazz,Jazz' && $q[0]{genre} eq 'Vocal Jazz' && genres($q[1]) eq 'Hard Rock,Rock,Pop/Rock');
ok('a local album isn\'t moved by Qobuz\'s tree', genres($q[2]) eq 'Vocal Jazz');
ok('MAI never asked for a Qobuz album, which has its own genre', !@maiAsked);
@treeAsked = ();
$SG->can('start')->(\@q);
ok('the tree not read again within the month', !@treeAsked);
%docs = (); @treeAsked = (); $treeBroken = 116;
my @q2 = ({ id => 21, extid => 'qobuz:album:21', title => 'H', genre => 'Hard Rock', genres => ['Hard Rock'] });
$SG->can('start')->(\@q2);
ok('a tree read part-way is not kept', !($docs{'stream-genres'} && $docs{'stream-genres'}[0]{qobuz}{at}) && genres($q2[0]) eq 'Hard Rock');

print "\n$pass/" . ($pass + $fail) . " streaming-genre tests passed.\n";
exit($fail ? 1 : 0);
