#!/usr/bin/perl
# Genres and styles from the web for every album (lms-plugin/MallardHelper/OnlineGenres.pm, item 287) against stand-ins for
# the store and Music & Artist Information: a library album keeps its tags' genres first and gains Discogs' after them, an
# untagged one gains them all; every album, streaming ones too, carries Discogs' styles (the Focus → Style facet); MAI's own
# genres when Discogs has no such release; each album asked once, untagged ones first, an empty answer again after a month;
# nothing asked while a server mirrors the store, Lyrion scans, or MAI isn't there.
use strict;
use warnings;
use FindBin;
use JSON::PP ();

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

our (%docs, $mirrored, $scanning, %enabled, @discogsAsked, @maiAsked, %discogs, %maiAnswer);
BEGIN {
	$INC{$_} = 1 for qw(Plugins/MusicArtistInfo/Discogs.pm Plugins/MusicArtistInfo/API.pm);   # MAI's own, loaded by its Plugin.pm (stood in below)
	$INC{'Plugins/MallardHelper/Store.pm'} = 1;
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
package Plugins::MallardHelper::Store;
sub doc { my $d = $main::docs{ $_[0] }; return $d ? ($d->[0], $d->[1]) : (undef, 0) }
sub view { doc(@_) }
sub put { my ($n, $v, $rev) = @_; my $cur = $main::docs{$n} ? $main::docs{$n}[1] : 0; return undef if ($rev // 0) != $cur; $main::docs{$n} = [ $v, $cur + 1 ]; $cur + 1 }
sub mirrored { $main::mirrored }
package Slim::Music::Import; sub stillScanning { $main::scanning }
package Slim::Utils::PluginManager; sub isEnabled { $main::enabled{ $_[1] } }
# Lyrion's timers: a step's short wait runs at once; a time-out (20 s) never comes, as an answer always does here.
package Slim::Utils::Timers; sub setTimer { my (undef, $when, $cb) = @_; $cb->() if $when - Time::HiRes::time() < 10 }
package Plugins::MusicArtistInfo::Discogs;
sub getAlbum { my ($class, $client, $cb, $args) = @_; push @main::discogsAsked, $args; $cb->($main::discogs{ $args->{album} }) }
package Plugins::MusicArtistInfo::API;
sub getAlbumGenres { my ($class, $cb, $args) = @_; push @main::maiAsked, $args; $cb->($main::maiAnswer{ $args->{album} } || {}) }
package main;
require Plugins::MallardHelper::OnlineGenres;
require Plugins::MallardHelper::Views;
my $OG = 'Plugins::MallardHelper::OnlineGenres';

sub lib { my ($id, $title, $artist, @g) = @_; +{ id => $id, offset => $id, title => $title, subtitle => $artist, origTitle => $title, origArtist => $artist,
	sortTitle => lc $title, sortArtist => lc $artist, nTitle => lc $title, nArtist => lc $artist, genre => $g[0], genres => [@g] } }
sub tidal { my ($id, $title, @g) = @_; +{ %{ lib($id, $title, 'Streamer', @g) }, extid => "tidal:album:$id" } }

# ---- the key an answer is kept under -----------------------------------------------------------------------------------
my $loveless = lib(1, 'Loveless', 'My Bloody Valentine', 'Rock');
ok('a library album: its favourites key, from the names Lyrion first gave', $OG->can('keyOf')->($loveless) eq 'k:loveless|my bloody valentine');
ok('a renamed album keeps its key (origTitle)', $OG->can('keyOf')->({ %$loveless, title => 'Loveless (Remaster)' }) eq 'k:loveless|my bloody valentine');
ok('a streaming album: its extid', $OG->can('keyOf')->(tidal(9, 'Souvlaki')) eq 'tidal:album:9');
ok('no title: no key', !defined $OG->can('keyOf')->({ title => '', subtitle => 'X' }));

# ---- stamping what is kept ----------------------------------------------------------------------------------------------
my @recs = ($loveless, lib(2, 'Nowhere', 'Ride'), lib(3, 'Disintegration', 'The Cure', 'No Genre'), tidal(4, 'Souvlaki', 'Rock'), lib(5, 'Unknown', 'Nobody', 'Pop'));
my $doc = { a => {
	'k:loveless|my bloody valentine' => { g => ['Electronic', 'Rock'], s => ['Shoegaze', 'Noise', 'Shoegaze'], at => 1 },
	'k:nowhere|ride' => { g => ['Rock'], s => ['Shoegaze', 'Indie Rock'], at => 1 },
	'k:disintegration|the cure' => { g => ['Rock'], s => ['Goth Rock'], at => 1 },
	'tidal:album:4' => { g => ['Pop'], s => ['Dream Pop'], at => 1 },
} };
my $n = $OG->can('stamp')->(\@recs, $doc);
ok('a tagged album: its tags\' genres first, the web\'s after (each once), its main genre the file\'s',
	"@{ $recs[0]{genres} }" eq 'Rock Electronic' && $recs[0]{genre} eq 'Rock');
ok('styles: Discogs\', each once', "@{ $recs[0]{styles} }" eq 'Shoegaze Noise');
ok('an untagged album: the web\'s genres, the first its main', "@{ $recs[1]{genres} }" eq 'Rock' && $recs[1]{genre} eq 'Rock');
ok('"No Genre" is no genre: the web\'s becomes its main', "@{ $recs[2]{genres} }" eq 'Rock' && $recs[2]{genre} eq 'Rock');
ok('a streaming album: styles, its genres left to StreamGenres', "@{ $recs[3]{styles} }" eq 'Dream Pop' && "@{ $recs[3]{genres} }" eq 'Rock');
ok('an album not looked up yet: untouched', "@{ $recs[4]{genres} }" eq 'Pop' && !exists $recs[4]{styles});
my $sig = $OG->can('signature')->();
ok('changes counted and the signature moved', $n >= 5 && $sig > 0);
ok('stamped again: nothing moves (no genre added twice)', $OG->can('stamp')->(\@recs, $doc) == 0 && $OG->can('signature')->() == $sig && "@{ $recs[0]{genres} }" eq 'Rock Electronic');

# ---- the Library's Focus → Style ---------------------------------------------------------------------------------------
my $ix = { records => \@recs, shown => \@recs };
my ($style) = grep { $_->{id} eq 'style' } @{ Plugins::MallardHelper::Views::facets($ix, [], 0)->{facets} };
ok('Focus → Style: right after Genre, by count', $style && $style->{label} eq 'Style' && $style->{values}[0]{value} eq 'Shoegaze' && $style->{values}[0]{count} == 2 && $style->{covered} == 4);
my $ids = join ' ', map { $_->{id} } @{ Plugins::MallardHelper::Views::facets($ix, [], 0)->{facets} };
ok('the facet order', $ids =~ /^lib genre style tag /);   # Lyrion's views first (item 295)
my $v = Plugins::MallardHelper::Views::libraryView($ix, { style => 'Shoegaze', sort => 'album' }, [], 0);
ok('the wall narrowed to a style', join(',', map { $_->{title} } @$v) eq 'Loveless,Nowhere');
ok('and a style left out', @{ Plugins::MallardHelper::Views::libraryView($ix, { style => '!Shoegaze', sort => 'album' }, [], 0) } == 3);

# ---- what is asked, and in which order ---------------------------------------------------------------------------------
my @lib = (lib(10, 'Tagged', 'A', 'Jazz'), lib(11, 'Bare', 'B'), lib(12, 'Done', 'C'), lib(13, 'Empty Long Ago', 'D'), lib(14, 'Empty Lately', 'E'), lib(15, 'Bare', 'B'));
my $now = time();
my $kept = { a => { 'k:done|c' => { g => ['Rock'], s => [], at => $now }, 'k:empty long ago|d' => { g => [], s => [], at => $now - 31 * 86400 },
	'k:empty lately|e' => { g => [], s => [], at => $now - 86400 } } };
my $todo = $OG->can('todo')->(\@lib, $kept, $now);
ok('asked: the untagged first, each album once, none answered, an empty answer again after a month',
	join(',', map { $_->{title} } @$todo) eq 'Bare,Empty Long Ago,Tagged');

# ---- the finding ------------------------------------------------------------------------------------------------------
%docs = (); %enabled = ('Plugins::MusicArtistInfo::Plugin' => 1);
%discogs = (Tagged => { title => 'A - Tagged', genre => ['Jazz', 'Funk / Soul'], style => ['Soul-Jazz'] }, Souvlaki => undef);
%maiAnswer = (Bare => { genres => ['Indie', 'Rock', 'Pop'] });
my @run = (lib(20, 'Tagged', 'A', 'Jazz'), lib(21, 'Bare', 'B'), tidal(22, 'Souvlaki', 'Rock'));
$run[0]{mbid} = 'mb-1';
$OG->can('start')->(\@run);
ok('Discogs asked for each, with the names and the release id', @discogsAsked == 3 && $discogsAsked[0]{artist} eq 'B' && (grep { ($_->{mbid} // '') eq 'mb-1' && $_->{album} eq 'Tagged' } @discogsAsked));
ok('MAI\'s own genres only for a library album Discogs doesn\'t know', @maiAsked == 1 && $maiAsked[0]{album} eq 'Bare');
my $a = $docs{'album-genres'}[0]{a};
ok('every answer kept, an empty one too', ref $a->{'k:tagged|a'} eq 'HASH' && "@{ $a->{'k:tagged|a'}{s} }" eq 'Soul-Jazz' && "@{ $a->{'k:bare|b'}{g} }" eq 'Indie Rock'
	&& ref $a->{'tidal:album:22'} eq 'HASH' && !@{ $a->{'tidal:album:22'}{g} } && $a->{'tidal:album:22'}{at} > 0);
ok('and stamped at once', "@{ $run[0]{genres} }" eq 'Jazz Funk / Soul' && "@{ $run[0]{styles} }" eq 'Soul-Jazz' && "@{ $run[1]{genres} }" eq 'Indie Rock');
@discogsAsked = ();
$OG->can('start')->(\@run);
ok('asked once: a second build asks nothing', !@discogsAsked);

@discogsAsked = (); %docs = ();
$mirrored = 1; $OG->can('start')->(\@run); $mirrored = 0;
ok('nothing asked while a server mirrors the store', !@discogsAsked && !$docs{'album-genres'});
$scanning = 1; $OG->can('start')->(\@run); $scanning = 0;
ok('nothing asked while Lyrion scans', !@discogsAsked);
%enabled = (); $OG->can('start')->(\@run);
ok('nothing asked without Music & Artist Information', !@discogsAsked);

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
