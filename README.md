# decent-plugin-ping-visualizer
This plugin for who self-host their visualizer and want the Decent to do a ping health check before uploading.

## Background
I have self-host my own visualizer in my home servers, for some reason. I believe some of you may have do so.
Thus, I have created this plugin to do a health check to ping your own visualizer server, once your Decent is ready to brew. 

You may also manual trigger the ping again at the App/Plugin/Settings.

## Screenshot
<img src="images/WhatsApp Image 2027-01-01 at 1.40.02 PM.jpeg" alt="" width="400">
<img src="images/WhatsApp Image 2027-01-01 at 4.06.37 PM.jpeg" alt="" width="400">
<img src="images/WhatsApp Image 2027-01-01 at 4.06.38 PM.jpeg" alt="" width="400">

## How to use
1. Download the ping_visualizer folder into your Decent tablet, put to the path de1app/plugins.
2. Restart the DE1app.
3. Go to App, extension/plugin, enabled the ping_visualizer and edit the url to your own visualizer server.

### For those who know what you are doing 
You may also change your url in the plugin.tcl file, at line 18:
```
set settings(target_url) "https://localhost:3000"
```
