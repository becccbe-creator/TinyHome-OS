package org.tinyhome.smoke;

import android.app.Activity;
import android.os.Bundle;
import android.util.Log;
import android.widget.TextView;

public class MainActivity extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView message = new TextView(this);
        message.setText("TinyHome OS - Android smoke test");
        message.setTextSize(24);
        setContentView(message);
        Log.i("TinyHomeSmoke", "ACTIVITY_STARTED");
    }
}
