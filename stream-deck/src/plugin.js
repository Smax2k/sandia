import streamDeck from "@elgato/streamdeck";
import { WarmthDialAction } from "./actions/warmth-dial.js";

streamDeck.logger.setLevel("info");
streamDeck.actions.registerAction(new WarmthDialAction());
streamDeck.connect();
