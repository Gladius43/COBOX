"""Create the local COBOX Weather shortcut for Apple Shortcuts on macOS."""
import argparse
import datetime
import tempfile
import plistlib
import subprocess
import uuid
from pathlib import Path

def uid():
    return str(uuid.uuid4()).upper()

actions = []
def action(identifier, **parameters):
    output = uid()
    actions.append({"WFWorkflowActionIdentifier": "is.workflow.actions."+identifier,
                    "WFWorkflowActionParameters": dict(parameters, UUID=output)})
    return output

def variable(identifier, label):
    return {"Type": "ActionOutput", "OutputUUID": identifier, "OutputName": label}

def attach(value):
    return {"WFSerializationType":"WFTextTokenAttachment","Value":value}

def tokens(*outputs):
    return {"WFSerializationType":"WFTextTokenString", "Value": {
        "string":"|".join("\ufffc" for _ in outputs), "attachmentsByRange": {
            "{%d, 1}" % (i*2):item for i,item in enumerate(outputs)}}}

# Public city centre. No request for the user's current location.
center = {"latitude": 50.45466, "longitude": 30.52380}
location = action("location", WFLocation={"placemark": {
    "region":{"center":center, "radius":141.17, "identifier":"Kyiv, Ukraine"},
    "location":dict(center, horizontalAccuracy=0.0, verticalAccuracy=-1.0, speed=-1.0,
                    course=-1.0, altitude=0.0, timestamp=datetime.datetime(2026, 1, 1)),
    "addressDictionary":{"CountryCode":"UA","Country":"Ukraine","Name":"Kyiv",
                         "FormattedAddressLines":["Kyiv", "Ukraine"],"City":"Kyiv"}}})
forecast = action("weather.forecast", WFWeatherCustomLocation=attach(variable(location, "Location")),
                  WFWeatherForecastType="Hourly")
group = uid()
action("repeat.each", WFControlFlowMode=0, GroupingIdentifier=group,
       WFInput=attach(variable(forecast, "Weather Conditions")))

def property_of_item(name):
    output = action("properties.weather.conditions", WFContentItemPropertyName=name,
                    WFInput=attach({"Type":"Variable","VariableName":"Repeat Item"}))
    return variable(output, name)

date = property_of_item("Date")
iso = action("format.date", WFDate=tokens(date), WFDateFormatStyle="Custom",
             WFDateFormat="yyyy-MM-dd'T'HH:mm:ssXXX")
temperature = property_of_item("Temperature")
condition = property_of_item("Condition")
action("gettext", WFTextActionText=tokens(variable(iso,"Formatted Date"), temperature, condition))
end = action("repeat.each", GroupingIdentifier=group, WFControlFlowMode=2)
action("text.combine", WFTextSeparator="New Lines", text=attach(variable(end, "Repeat Results")))

doc = {"WFWorkflowName":"COBOX Weather", "WFWorkflowActions":actions,
       "WFWorkflowClientVersion":"3607.0.2", "WFWorkflowMinimumClientVersion":900,
       "WFWorkflowMinimumClientVersionString":"900", "WFWorkflowTypes":[],
       "WFWorkflowIcon":{"WFWorkflowIconGlyphNumber":61440,"WFWorkflowIconStartColor":-1263359489},
       "WFWorkflowInputContentItemClasses":[],"WFWorkflowImportQuestions":[]}
out = Path(__file__).resolve().parents[1]/"dist"/"COBOX Weather.shortcut"
out.parent.mkdir(exist_ok=True)
options = argparse.ArgumentParser()
options.add_argument("--mode",choices=["people-who-know-me", "anyone"],default="people-who-know-me",
                     help="The anyone mode sends a copy of the shortcut to Apple for validation.")
args = options.parse_args()
with tempfile.TemporaryDirectory() as directory:
    src = Path(directory)/"source.shortcut"
    dest = Path(directory)/out.name
    src.write_bytes(plistlib.dumps(doc, fmt=plistlib.FMT_XML))
    subprocess.run(["/usr/bin/shortcuts","sign","--mode",args.mode,
                    "--input",str(src),"--output",str(dest)],check=True)
    signed = dest.read_bytes()
    if len(signed) < 128 or signed.startswith((b"<?xml", b"bplist")):
        raise ValueError("Missing macOS signature")
    out.write_bytes(signed)
