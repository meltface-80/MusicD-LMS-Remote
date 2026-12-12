package Plugins::MallardHelper::HomeSingles;

# SINGLES ON HOME (owner, 12 Dec, bug-list item 286; a user's: "still seeing the odd single showing up here"). Home's rows
# and the random walls leave out a release Lyrion calls a SINGLE (its release type, `kinds` on the record: the file's
# RELEASETYPE, or Qobuz's / TIDAL's own type for an imported album) unless the settings say `homeSingles` true (Settings →
# Home Screen → Singles on Home, both apps). Only Lyrion's word counts: an album with no release type is an album, never
# guessed from its length; an EP is not a single. The Library, Search, an artist's page and Focus → Types still show them.
# Where: Not played (its row and wall), the Random albums row and wall (today's kept set read through it too), a genre's or
# a decade's random wall, the Album of the Day, Random Album (play-unheard, the phone's own list), and the Library ROW on
# Home (the apps ask it with home=1: the same as the Library's own `type` "!single", so it is kept apart in the views'
# memory). ApiBrowse.pm, ApiRadio.pm, Api.pm; lms-plugin/test/homesingles.t.

use strict;
use Plugins::MallardHelper::Settings;
# Store is named in full and loaded by Lyrion: the pure half loads outside it.

# Is [rec] a single, by Lyrion's release type?
sub single {
	my $r = shift;
	return (ref $r eq 'HASH' && ref $r->{kinds} eq 'ARRAY' && grep { defined $_ && $_ eq 'single' } @{ $r->{kinds} }) ? 1 : 0;
}

# Do the settings [s] show singles on Home? Only when switched on (stored true).
sub shownIn { my $s = shift; (ref $s eq 'HASH' && Plugins::MallardHelper::Settings::_isTrue($s->{homeSingles})) ? 1 : 0 }

# The stored settings' answer.
sub shown { my ($s) = eval { Plugins::MallardHelper::Store::view('settings') }; shownIn($s) }

# [list] (records) as Home shows it: without the singles unless [show] (default: the settings' answer).
sub keep {
	my ($list, $show) = @_;
	$show = shown() unless defined $show;
	return $list if $show || ref $list ne 'ARRAY';
	return [ grep { !single($_) } @$list ];
}

# The Library wall's query [q] as Home's Library row asks it (home=1): its Types "!single" added unless [show]; `home` is
# never passed on. Any other query comes back as it was.
sub query {
	my ($q, $show) = @_;
	return $q unless ref $q eq 'HASH' && exists $q->{home};
	my %c = %$q;
	my $home = delete $c{home};
	$home = $home->[0] if ref $home eq 'ARRAY';
	$show = shown() unless defined $show;
	return \%c if $show || !defined $home || "$home" ne '1';
	my $t = $c{type};
	$c{type} = [ (ref $t eq 'ARRAY' ? @$t : defined $t ? ($t) : ()), '!single' ];
	return \%c;
}

1;
