
Before anyone can translate your project, you must first generate PO files for all the translatable text.
That's what the script at the bottom of the article is for.


## Setup
- Install Ruby on your machine
- Install the Zlib gem
- Copy the script into a file on your machine named `generate_po_file.rb`


## Usage
Open a console in the script's directory, and execute it with these parameters:
`generate_po_file.rb <game_directory> <out_file> <lang_code> <base_translation_file> <base_translation_file> ...`
You can always execute it without arguments to print the usage.


## Parameters
**`game_directory`**
Path to the game's root directory, where `oneshot.exe` is.
It's where it'll look for the `Data` directory from.

**`out_file`**
Output file path.
Creates a single file with the name given here.

**`lang_code`**
Language code the resulting translation file will have.

**`base_translation_file`**
Optional, repeatable.
Path to a translation file to pull already translated text from.


## Notes

### Text Accounted For
The script consistently accounts for text from:
- Actor names
- Item names/descriptions
- Text commands in common/map events
- Choice commands in common/map events

And it attempts accounting for hardcoded text from:
- `EdText` and `tr` calls in script commands and branch script conditions in common/map events
- `EdText` and `tr` calls in all script

These are unreliable and will not cover certain edge cases.
Avoid writing any user-facing text via script where possible.
If unavoidable, use regular RMXP text commands to mirror the text that'd be displayed via script.
See Frostide's `INIT` map -> `script-called translations` event for example.


### Base Translation Files
Translators shouldn't need to re-translate the entire game for projects that are heavily based on vanilla content.
By supplying base translation files (`base_translation_file`), the generated translation file will include already translated text, and only for strings that are actually used in your project.

You can also use this to update your project's translation file after adding/removing content by supplying the vanilla translation file and your old translation file:
`generate_po_file.rb ./ ./Languages/mod_ru_v2.po ru ./Languages/vanilla_ru.po ./Languages/mod_ru_v1.po`

The resulting translation file will be split into blocks, each indicating which base translation file they're based on.
This helps you tell a text's origin.

Note that if some text appears in multiple base translation files with different translations, then it will only include the translation from the latest base translation file supplied.
i.e. If you supply the script with `vanilla_ru.po` containing:
```
msgid "Hello"
msgstr "Привет"
```
And `ru_v1.po` containing:
```
msgid "Hello"
msgstr "Здравствуйте"
```
The result will only contain:
```
msgid "Hello"
msgstr "Здравствуйте"
```


### Metadata
The created translation file features additional metadata over msgids, indicating where the text originated from, and what comments might've been related to it.
The origin is especially useful as you're able to quickly pinpoint where the text is actually used should you need to change it.

Keep in mind that entries from base translation files will feature **your project's** comments/origin, ignoring what they might've had in the base translation file.


### Use a Diffing Tool
Use a diffing tool when updating your translation files so you can tell what text was added/removed/modified.


### Review/Edit Before Distribution
Since the process is fully automated, it may include something you don't want included, or lack something you do want included:
- Joke text that shouldn't be translated (e.g. Gir's first event in OneShot 2016)
- Unconventional use of text that should be translated (e.g. Frostide's `LETTER-FIRST-1`, `niko_please_repeating`)
- **Potentially your full name in a base translation file's block source**

In the end, you're responsible for what you distribute.


## The Script
```embed-ruby
{
	"PATH": "vault://Assets/generate_po_file.rb",
	"TITLE": "PO Generating Script"
}
```