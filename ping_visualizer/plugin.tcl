set plugin_name "ping_visualizer"

namespace eval ::plugins::${plugin_name} {
    variable author "KM"
    variable contact ""
    variable version 1.3
    variable name "Ping Visualizer"
    variable description "Pings your self-hosted Visualizer server when the DE1 is ready to brew and displays a status alert with the URL."

    variable settings
    variable page_name "plugin_ping_visualizer_page_default"
    variable status_text "Status: Not tested yet"
    variable pinged_since_wake 0

    proc check_settings {} {
        variable settings
        if {![info exists settings(target_url)] || [string trim $settings(target_url)] eq ""} {
            set settings(target_url) "https://localhost:3000"
        }
    }

    proc save_settings {} {
        variable settings
        set settings(target_url) [string trim $settings(target_url)]
        check_settings
        save_plugin_settings ping_visualizer
        msg -INFO "ping_visualizer: Saved target_url = $settings(target_url)"
    }

    # Custom TLS socket wrapper to force SNI (-servername) for reverse proxies like Nginx Proxy Manager
    proc sni_socket {args} {
        set opts [lrange $args 0 end-2]
        set host [lindex $args end-1]
        set port [lindex $args end]

        if {[lsearch -exact $opts "-servername"] == -1 && ![regexp {^\d+\.\d+\.\d+\.\d+$} $host]} {
            return [::tls::socket -servername $host {*}$opts $host $port]
        }
        return [::tls::socket {*}$opts $host $port]
    }

    # de1app calls preload and uses its return value as the plugin's UI entry page
    proc preload {} {
        variable page_name
        check_settings
        build_ui $page_name
        return $page_name
    }

    proc build_ui {page_name} {
        add_de1_page "$page_name" "settings_message.png" "default"

        # Page title
        add_de1_text $page_name 1280 300 \
            -text [translate "Ping Visualizer"] \
            -font Helv_20_bold -fill "#444444" -anchor "center"

        # URL label
        add_de1_text $page_name 480 490 \
            -text [translate "Visualizer URL:"] \
            -font Helv_10_bold -fill "#444444" -anchor "nw"

        # Editable URL input box
        add_de1_widget $page_name entry 480 570 \
            {} \
            -font Helv_8 -width 50 -canvas_anchor "nw" \
            -borderwidth 1 -bg "#fbfaff" -foreground "#4e85f4" \
            -textvariable ::plugins::ping_visualizer::settings(target_url) \
            -relief flat -highlightthickness 1 -highlightcolor "#000000"

        # Live status display on settings page
        add_de1_variable $page_name 1280 800 \
            -text "" -font Helv_10 -fill "#444444" -anchor "center" \
            -textvariable {$::plugins::ping_visualizer::status_text}

        # Test Ping button
        dui add dbutton $page_name 650 1250 1150 1370 \
            -shape round -radius 30 \
            -fill "#2d9cdb" \
            -label [translate "Test Ping"] \
            -label_font Helv_10_bold -label_fill "#ffffff" \
            -command {
                ::plugins::ping_visualizer::save_settings
                ::plugins::ping_visualizer::ping_now
            }

        # Done (Save & Return) button
        dui add dbutton $page_name 1410 1250 1910 1370 \
            -shape round -radius 30 \
            -fill "#4e85f4" \
            -label [translate "Done"] \
            -label_font Helv_10_bold -label_fill "#ffffff" \
            -command {
                ::plugins::ping_visualizer::save_settings
                fill_extensions_listbox
                page_to_show_when_off extensions
            }
    }

    proc main {} {
        package require http
        package require tls

        check_settings
        ::http::register https 443 ::plugins::ping_visualizer::sni_socket

        # Listen for DE1 state & substate transitions
        if {[info commands ::de1::event::listener::on_all_state_change_add] ne ""} {
            ::de1::event::listener::on_all_state_change_add ::plugins::ping_visualizer::on_state_change
        } else {
            # Fallback if running an older de1app build without the event listener API
            trace add variable ::de1(state) write ::plugins::ping_visualizer::on_state_trace
            trace add variable ::de1(substate) write ::plugins::ping_visualizer::on_state_trace
        }

        # If the DE1 is already awake and ready when de1app connects, check once after 5s
        after 5000 ::plugins::ping_visualizer::check_ready_and_ping
        msg -INFO "ping_visualizer: Loaded v$::plugins::ping_visualizer::version (waiting for Idle/ready)"
    }

    proc on_state_change {event_dict} {
        set state ""
        set substate ""
        if {[dict exists $event_dict this_state]} {
            set state [dict get $event_dict this_state]
        }
        if {[dict exists $event_dict this_substate]} {
            set substate [dict get $event_dict this_substate]
        }
        check_ready_and_ping $state $substate
    }

    proc on_state_trace {name1 name2 op} {
        check_ready_and_ping
    }

    proc check_ready_and_ping {{state ""} {substate ""}} {
        variable pinged_since_wake

        if {$state eq ""} {
            catch { set state $::de1_num_state($::de1(state)) }
        }
        if {$substate eq ""} {
            catch { set substate $::de1_substate_types($::de1(substate)) }
        }

        # Reset whenever the machine sleeps so the next warm-up triggers the alert again
        if {$state eq "Sleep" || $state eq "GoingToSleep"} {
            set pinged_since_wake 0
            return
        }

        # Fire once when the machine finishes warming up and is ready to brew
        if {$state eq "Idle" && $substate eq "ready"} {
            if {!$pinged_since_wake} {
                set pinged_since_wake 1
                msg -INFO "ping_visualizer: Machine ready to brew (Idle/ready). Pinging Visualizer..."
                after 500 ::plugins::ping_visualizer::ping_now
            }
        }
    }

    proc show_alert {message} {
        # On-screen de1app shoutout banner
        catch { popup $message }
        # Android native toast fallback
        catch { borg toast $message }
    }

    proc ping_now {} {
        variable settings
        variable status_text

        check_settings
        set url [string trim $settings(target_url)]

        # Add https:// if user omitted the scheme
        if {![string match "http://*" $url] && ![string match "https://*" $url]} {
            set url "https://$url"
        }

        set ok 0
        set detail ""

        if {[catch {
            # Re-register right before each ping so other plugins cannot overwrite SNI
            ::http::register https 443 ::plugins::ping_visualizer::sni_socket

            set token [::http::geturl $url -timeout 5000 -method HEAD]
            set status [::http::status $token]
            set ncode [::http::ncode $token]
            ::http::cleanup $token

            if {$status eq "ok" && $ncode >= 200 && $ncode < 500} {
                set ok 1
                set detail "HTTP $ncode"
            } else {
                set detail "status=$status code=$ncode"
            }
        } err]} {
            set detail "$err"
        }

        if {$ok} {
            set status_text "Status: UP ($detail)"
            msg -INFO "ping_visualizer: UP ($detail) - $url"
            show_alert "Visualizer UP ($detail)\n$url"
        } else {
            set status_text "Status: DOWN ($detail)"
            msg -ERROR "ping_visualizer: DOWN ($detail) - $url"
            show_alert "Visualizer DOWN ($detail)\n$url"
        }

        return $ok
    }
}