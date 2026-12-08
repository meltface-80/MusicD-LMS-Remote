package Plugins::MallardHelper::ApiSignal;

# THE SIGNAL PATH, CONFIRMED BY THE PHONE (item 180; SignalPath.pm says what is said):
#   POST /mallard/api/phone/path { player_id, id, form, phone: { decoder, pcm, rate, ch, header_gain_db, made, gain_db, out,
#        out_rate, out_bits, bytes, sha256, sha1, clipped, gain_by, gain_back_db } } → { format, signal, confirmed }
# [made]: the MALLARD comment of the Opus file the phone played ("f64", "" for none; absent from an older Mallard).
# [header_gain_db]: the OpusHead gain of the very item it plays; [bytes], [sha256], [sha1]: its copy, once whole (item 278);
# [clipped]: samples it held at full scale; [gain_by]: where it gave the header gain back (float, dac, software, none) and
# [gain_back_db] how much of it.
# The phone says what it did with track [id] in [form] ("orig", "opus", "opus128", "opus96"); the plugin reads what it made
# from the files themselves and answers the whole path. Kept per player for Now playing on the other screens (ApiZones).

use strict;
use File::Spec::Functions qw(catfile);
use Plugins::MallardHelper::JS;
use Plugins::MallardHelper::Opus;
use Plugins::MallardHelper::PhoneFiles;
use Plugins::MallardHelper::SignalPath;
use Plugins::MallardHelper::Engine;

sub posts { ('phone/path' => \&_path) }

my $SP = 'Plugins::MallardHelper::SignalPath';
my %SERVICE = (qobuz => 'Qobuz', tidal => 'TIDAL');

sub _num { my $v = shift; defined $v && !ref $v && "$v" =~ /^\s*-?\d+(?:\.\d+)?\s*$/ ? 0 + $v : undef }
sub _str { my $v = shift; defined $v && !ref $v ? '' . $v : '' }

# The source as it is: a FLAC's own header (the library's file, or the service's track as the plugin fetched it), else what
# Lyrion's library says of it.
sub source {
	my $id = shift;
	if ($id =~ /^\d+$/) {
		my $t = eval { Slim::Schema->find('Track', $id) } or return {};
		my $s = { type => $t->content_type, rate => $t->samplerate, bits => $t->samplesize, ch => $t->channels, bitrate => $t->bitrate, read => 'lyrion' };
		my $path = !$t->remote ? eval { Slim::Utils::Misc::pathFromFileURL($t->url) } : undef;
		if ($path && ($s->{type} // '') =~ /^(?:flc|flac)$/ and my $h = $SP->can('flacInfo')->($path)) { $s = { %$s, %$h, read => 'file' } }
		return $s;
	}
	my ($svc) = $id =~ /^(qobuz|tidal)-\d+$/ or return {};
	for my $type (qw(flc mp3 mp4)) {
		my $f = Plugins::MallardHelper::PhoneFiles::srcFile($id, $type);
		next unless $f && -s $f;
		my $h = $type eq 'flc' ? $SP->can('flacInfo')->($f) : undef;
		return { type => $type, service => $SERVICE{$svc}, ($h ? (%$h, read => 'file') : ()) };
	}
	return { service => $SERVICE{$svc} };
}

sub _phone {
	my $p = shift;
	return undef unless ref $p eq 'HASH';
	my $pcm = _str($p->{pcm});
	return { decoder => substr(_str($p->{decoder}), 0, 60), pcm => ($pcm =~ /^(?:float|8|16|24|32)$/ ? $pcm : ''), rate => _num($p->{rate}),
		ch => _num($p->{ch}), headerGainDb => _num($p->{header_gain_db}), gainDb => _num($p->{gain_db}),
		made => (defined $p->{made} && !ref $p->{made} ? (_str($p->{made}) =~ /^(\w{1,16})$/ ? "$1" : '') : undef),
		out => (_str($p->{out}) eq 'usb' ? 'usb' : 'android'), outRate => _num($p->{out_rate}), outBits => _num($p->{out_bits}),
		bytes => _num($p->{bytes}), sha256 => (_str($p->{sha256}) =~ /^([0-9a-fA-F]{64})$/ ? lc $1 : undef),
		sha1 => (_str($p->{sha1}) =~ /^([0-9a-fA-F]{40})$/ ? lc $1 : undef), clipped => _num($p->{clipped}),
		gainBy => (_str($p->{gain_by}) =~ /^(float|dac|software|none)$/ ? "$1" : undef), gainBackDb => _num($p->{gain_back_db}) };
}

# The file the plugin sends for track [id] as [kbps] (0: the file itself): its Opus, the library's file, or a streaming track's
# source as fetched. undef when it hasn't one now.
sub served {
	my ($id, $kbps) = @_;
	if ($kbps) { my $f = Plugins::MallardHelper::PhoneFiles::opusFile($id, $kbps); return $f && -s $f ? $f : undef }
	if ($id =~ /^\d+$/) {
		my $t = eval { Slim::Schema->find('Track', $id) } or return undef;
		my $p = !$t->remote ? eval { Slim::Utils::Misc::pathFromFileURL($t->url) } : undef;
		return $p && -f $p ? $p : undef;
	}
	for my $type (qw(flc mp3 mp4)) { my $f = Plugins::MallardHelper::PhoneFiles::srcFile($id, $type); return $f if $f && -s $f }
	return undef;
}

# [path]'s length and digest, { bytes, kind, hash }, to [cb]: hashed a time slice at a time (Lyrion is one thread; a hi-res
# FLAC is hundreds of MB) and only when the phone's copy is that long, kept by the file's length and date.
my %DIGEST;
sub facts {
	my ($path, $theirs, $cb) = @_;
	my @st = $path ? stat $path : ();
	return $cb->(undef) unless @st;
	my $facts = { bytes => 0 + $st[7] };
	return $cb->($facts) unless defined $theirs && $theirs == $st[7];
	my $key = "$path|$st[7]|$st[9]";
	return $cb->({ %$facts, %{ $DIGEST{$key} } }) if $DIGEST{$key};
	my $kept = sub { my ($kind, $hash) = @_; %DIGEST = () if keys %DIGEST > 64; $DIGEST{$key} = { kind => $kind, hash => $hash } if $hash; $cb->({ %$facts, kind => $kind, hash => $hash }) };
	return $kept->(Plugins::MallardHelper::Engine::digest($path)) unless $INC{'Slim/Utils/Timers.pm'};
	Plugins::MallardHelper::Engine::digestSliced($path, $kept);
}

sub _path {
	my ($q, $done) = @_;
	my ($player, $id, $form) = (_str($q->{player_id}), _str($q->{id}), _str($q->{form}));
	return $done->(400, { error => 'id and form required' }) unless $id =~ /^(?:\d+|(?:qobuz|tidal)-\d+)$/ && $form =~ /^(?:orig|opus|opus128|opus96)$/;
	my $kbps = $form eq 'orig' ? 0 : Plugins::MallardHelper::Opus::bitrate($form eq 'opus' ? 256 : substr($form, 4));
	my $file = $kbps ? Plugins::MallardHelper::PhoneFiles::opusFile($id, $kbps) : undef;
	my $made = $file && -s $file ? $SP->can('opusMade')->($file) : undef;
	my $phone = _phone($q->{phone});
	facts($kbps ? ($made ? $file : undef) : served($id, 0), $phone ? $phone->{bytes} : undef, sub {
		my $r = $SP->can('build')->({ form => $form, source => source($id), made => $made, file => shift, phone => $phone });
		_answer($player, $id, $form, $r, $done);
	});
}

sub _answer {
	my ($player, $id, $form, $r, $done) = @_;
	if (length $player) {
		my $was = $SP->can('seen')->($player);
		$SP->can('seen')->($player, { id => $id, form => $form, %$r });
		Slim::Utils::Log::logger('plugin.mallardhelper')->info("phone $player: track $id plays as " . $r->{signal}{lines}[0]
			. ($r->{confirmed} ? '' : ' (not confirmed by the phone)')) unless $was && $was->{id} eq $id && $was->{confirmed} == $r->{confirmed};
	}
	$done->(200, { format => $r->{format}, signal => $r->{signal}, confirmed => $r->{confirmed} ? \1 : \0 });
}

1;
