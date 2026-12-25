#!/usr/bin/ruby

# Script based on https://github.com/Astrabit-ST/osfm-mkxp-z/blob/dev/scripts/utils/mklangsrc.rb

def usage()
<<~TEXT
# Usage
generate_po_file.rb <game_directory> <out_file> <lang_code> <base_translation_file> <base_translation_file> ...

# Parameters
- game_directory
Path to the game's root directory, where `oneshot.exe` is.
It's where it'll look for the `Data` directory from.

- out_file
Output file path.
Creates a single file with the name given here.

- lang_code
Language code the resulting translation file will have.

- base_translation_file
Optional, repeatable.
Path to a translation file to pull already translated text from.
TEXT
end

require 'zlib'

# Dummy RGSS template for unmarshalling
module RPG
  class Actor; attr_reader :name; end
  class Map; attr_reader :events; end
  class MapInfo; attr_reader :name; attr_reader :parent_id; end
  class Event
    attr_reader :name
    attr_reader :pages
    attr_reader :x
    attr_reader :y
    class Page
      attr_reader :list
      class Condition; end
      class Graphic; end
    end
  end
  class EventCommand; attr_reader :code; attr_reader :parameters; end
  class CommonEvent; attr_reader :name; attr_reader :list; end
  class Item; attr_reader :name; attr_reader :description; end
  class AudioFile; end
  class MoveRoute; end
  class MoveCommand; end
end
class Table; def self._load(foo); end; end
class Color; def self._load(foo); end; end
class Tone; def self._load(foo); end; end

# Various escape functions
# https://stackoverflow.com/questions/8639642/best-way-to-escape-and-unescape-strings-in-ruby
module Escape
	# Ruby
	UNESCAPES = {
		'a' => "\x07", 'b' => "\x08", 't' => "\x09",
		'n' => "\x0a", 'v' => "\x0b", 'f' => "\x0c",
		'r' => "\x0d", 'e' => "\x1b", "\\" => "\x5c",
		'"' => "\x22", "'" => "\x27"
	}
	ESCAPES = {
		"\x07" => 'a', "\x08" => 'b', "\x09" => 't',
		"\x0a" => 'n', "\x0b" => 'v', "\x0c" => 'f',
		"\x0d" => 'r', "\x1b" => 'e', "\x5c" => "\\",
		"\x22" => '"'
	}

	def self.unescape(str)
		str.gsub(/\\(?:([#{Regexp.escape(UNESCAPES.keys.join)}])|u([\da-fA-F]{4}))|\\0?x([\da-fA-F]{2})/) do
			if $1
				UNESCAPES[$1]
			elsif $2 # escape \u0000 unicode
				["#$2".hex].pack('U*')
			elsif $3 # escape \0xff or \xff
				[$3].pack('H2')
			end
		end
	end

	def self.escape(str)
		str.gsub(/[#{Regexp.escape(ESCAPES.keys.join)}]/) do |m|
			"\\" + ESCAPES[m]
		end
	end
end

class Translation_entry
	attr_reader :msgid
	attr_accessor :msgstr_parts, :context_parts, :comment_parts, :dumpable
	
	def initialize(msgid)
		raise "Attempted creating <Translation_entry> with a `nil` msgid" if msgid.nil?
		@msgid = msgid
		@msgstr_parts = []
		@context_parts = []
		@comment_parts = []
		@dumpable = false
	end
	
	def dump_to_file(file)
		return if !@dumpable || @msgid == "LOC_VERSION" || @msgid == $lang_code || @msgid.empty?
		
		@comment_parts.uniq().each do |c|
			file.puts("#. #{c}")
		end
		
		@context_parts.uniq().each do |c|
			file.puts("#: #{c}")
		end
		
		file.puts("msgid \"#{Escape.escape(@msgid)}\"")
		
		if @msgstr_parts.empty?
			file.puts("msgstr \"\"")
		else
			file.write("msgstr ")
			@msgstr_parts.each do |str|
				file.puts("\"#{Escape.escape(str)}\"")
			end
		end
		
		file.puts()
	end
end

class Translation_index
	attr_reader :source
	
	def initialize(source)
		@source = source
		@entries = {}
		@order = []
	end
	
	def get_or_create_entry(msgid)
		entry = @entries[msgid]
		
		if !entry
			entry = Translation_entry.new(msgid)
			@entries[msgid] = entry
			@order.push(msgid)
		end
		
		return entry
	end
	
	def get_entry(msgid)
		return @entries[msgid]
	end
	
	def each_entry_ordered()
		@order.each do |msgid|
			yield msgid, @entries[msgid]
		end
	end
	
	def dump_to_file(file)
		file.puts("# ----------------------------------------")
		file.puts("# Source: #{@source}")
		file.puts()
		
		@order.each do |msgid|
			@entries[msgid].dump_to_file(file)
		end
	end
end

def index_base_translation(po_file)
	index = Translation_index.new(File.absolute_path(po_file))
	
	current_msgid = nil
	is_continuing_msgid = false
	File.readlines(po_file, encoding: 'UTF-8').each do |line|
		line = line.strip()
		if line.start_with?("msgid ")
			current_msgid = Escape.unescape(line[7..-2])
			is_continuing_msgid = true
		elsif line.start_with?("msgstr ")
			index.get_or_create_entry(current_msgid).msgstr_parts.push(Escape.unescape(line[8..-2]))
			is_continuing_msgid = false
		elsif line.start_with?('"')
			if is_continuing_msgid
				current_msgid += Escape.unescape(line[1..-2])
			else
				index.get_entry(current_msgid).msgstr_parts.push(Escape.unescape(line[1..-2]))
			end
		end
	end
	
	return index
end

def get_msgids_from_script(script)
	script.scan(/(?:\btr|EdText\.\w+)\(\s*(['"])(.+?)\1\s*\)/) do |quote_char, msgid|
		msgid = Escape.unescape(msgid)
		next if msgid =~ /^\s*$/
		
		valid = true
		msgid.each_char.with_index do |char, i|
			if char == quote_char
				if i == 0 || msgid[i - 1] != '\\'
					valid = false
					break
				end
			end
		end
		if !valid
			warn("WARNING : Skipping interpreted text in script: #{msgid}")
			next
		end
		
		yield msgid
	end
end

def index_command(msgid, context, comment)
	msgid = msgid.force_encoding('UTF-8')
	entry = $game_po_index.get_or_create_entry(msgid)
	entry.context_parts.push(context) if context && context !~ /^\s*$/
	entry.comment_parts.push(comment) if comment && comment !~ /^\s*$/
end

def index_command_list(location_string, commands)
	comment = nil
	i = 0
	while i < commands.size
		case commands[i].code
		when 101 # Message Box (+401)
			msgid = commands[i].parameters[0].rstrip
			loop do
				i += 1
				break if commands[i].code != 401
				msgid = "#{msgid} #{commands[i].parameters[0].rstrip()}"
			end
			msgid.gsub!(/\s*\\n\s*/, '\\n')
			msgid.strip!()
			
			index_command(msgid, "#{location_string}.command[#{i}].text", comment) unless msgid.empty?
			comment = nil
			
		when 102 # Choices
			commands[i].parameters[0].each_with_index do |msgid, j|
				index_command(msgid, "#{location_string}.command[#{i}].choice[#{j}]", comment) unless msgid.empty?
			end
			i += 1
			comment = nil
			
		when 108 # Comment (+408)
			comment_parts = []
			loop do
				comment_parts.push(commands[i].parameters[0].strip())
				i += 1
				break if commands[i].code != 408
			end
			comment = comment_parts.join(' ')
			
		when 111 # Conditional Branch
			if commands[i].parameters[0] == 12 # Script
				get_msgids_from_script(commands[i].parameters[1]) do |msgid|
					index_command(msgid, "#{location_string}.command[#{i}].script_condition", comment) unless msgid.empty?
				end
			end
			i += 1
			comment = nil
			
		when 355 # Script (+655)
			script_parts = []
			loop do
				script_parts.push(commands[i].parameters[0].strip())
				i += 1
				break if commands[i].code != 655
			end
			
			get_msgids_from_script(script_parts.join(' ')) do |msgid|
				index_command(msgid, "#{location_string}.command[#{i}].script", comment) unless msgid.empty?
			end
			comment = nil
			
		else
			comment = nil
			i += 1
		end
	end
end

def load_rxdata(*path)
  Marshal.load(File.binread(File.join(*path)))
end

def yes_no_prompt(message)
	puts(message)
	return (STDIN.gets() || "").strip().downcase() == 'y'
end

# ----------------------------------------------------------------------------------------------------

if ARGV.size < 3
	abort(usage())
end
game_dir = ARGV[0]
out_file = ARGV[1]
$lang_code = ARGV[2]

if File.file?(out_file)
	warn("WARNING : Target output location `#{out_file}` already exists.")
	abort("Aborted.") if !yes_no_prompt("Overwrite? [y/N]")
end

missing_base_po_files = []
existing_po_files = []
(3..ARGV.length-1).each do |i|
	if File.file?(ARGV[i])
		existing_po_files.push(ARGV[i])
	else
		missing_base_po_files.push(ARGV[i])
	end
end 

if !missing_base_po_files.empty?
	warn("WARNING : Base PO files not found:")
	warn(missing_base_po_files)
	abort("Aborted.") if !yes_no_prompt("Continue? [y/N]")
end

base_po_indexes = []
existing_po_files.each do |file_path|
	base_po_indexes.push(index_base_translation(file_path))
end 

$game_po_index = Translation_index.new("GAME FILES")

# Actors
load_rxdata(game_dir, "Data", "Actors.rxdata").each_with_index do |actor, i|
  next if !actor || actor.name.empty?
  index_command(actor.name, "actor[#{i}].name", nil)
end

# Items
load_rxdata(game_dir, "Data", "Items.rxdata").each_with_index do |item, i|
	next if !item
	index_command(item.name, "item[#{i}].name", nil) unless item.name.empty?
	index_command(item.description, "item[#{i}].description", nil) unless item.description.empty?
end

# Common events
load_rxdata(game_dir, "Data", "CommonEvents.rxdata").each do |event|
  index_command_list("CommonEvents/#{event.name}", event.list) if event
end

# Map events
map_infos = load_rxdata(game_dir, "Data", "MapInfos.rxdata")
map_infos.each do |map_id, map_info|
	path_parts = []
	parent_id = map_id
	begin
		parent_map = map_infos[parent_id]
		path_parts.push(parent_map.name)
		parent_id = parent_map.parent_id
	end while parent_id != 0
	map_path = path_parts.reverse().join('/')
	
	load_rxdata(game_dir, "Data", sprintf('Map%03d.rxdata', map_id)).events.sort.each do |_, event|
		event.pages.each_with_index do |page, i|
			index_command_list("#{map_path}.at{#{event.x};#{event.y}}.page[#{i+1}]", page.list)
		end
	end
end

# Scripts
load_rxdata(game_dir, "Data", "xscripts.rxdata").each do |script_index, script_name, script|
	Zlib::Inflate.inflate(script).each_line.with_index do |line, line_num|
		get_msgids_from_script(line) do |msgid|
			index_command(msgid, "scripts/#{script_name}:#{line_num+1}", nil) unless msgid.empty?
		end
	end
end


# Set dump marks
$game_po_index.each_entry_ordered do |msgid, entry|
	entry.dumpable = true
	base_po_indexes.reverse_each do |base_index|
		base_entry = base_index.get_entry(msgid)
		if base_entry
			entry.dumpable = false
			base_entry.dumpable = true
			base_entry.context_parts = entry.context_parts.dup()
			base_entry.comment_parts = entry.comment_parts.dup()
			break
		end
	end
end

# Dump
File.open(out_file, 'w') do |file|
	lang_code_text = ""
	base_po_indexes.reverse_each do |base_index|
		lang_code_entry = base_index.get_entry($lang_code)
		if lang_code_entry
			lang_code_text = lang_code_entry.msgstr_parts.join()
			break
		end
	end
	lang_code_text = "__CHANGE ME__" if lang_code_text.empty?

	file.puts("# Auto-Generated OneShot Translation Template")
	file.puts("# Additional info: https://zimberzimber.github.io/oneshot-modding-guide/layers/translation/generating_translation_files.html")
	file.puts()
	file.puts('msgid ""')
	file.puts('msgstr ""')
	file.puts("\"Content-Type: text/plain; charset=UTF-8\\n\"")
	file.puts()
	file.puts("# Language code")
	file.puts("msgid \"#{$lang_code}\"")
	file.puts("msgstr \"#{lang_code_text}\"")
	file.puts()
	file.puts("# Localization version")
	file.puts('msgid "LOC_VERSION"')
	file.puts('msgstr "__CHANGE ME__"')
	file.puts()
	
	base_po_indexes.each do |base_index|
		base_index.dump_to_file(file)
	end
	
	$game_po_index.dump_to_file(file)
end

puts("Written file to: #{out_file}")